import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/coach/hip_invite_gateway.dart';
import 'package:hiplab/hip/control/hip_invites.dart';
import 'package:hiplab/hip/control/hip_membership.dart';
import 'package:hiplab/hip/platform/hip_revenuecat.dart';
import 'package:hiplab/hip/ui/hip_membership_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _member = r'$RCAnonymousID:0123456789abcdef0123456789abcdef';
const _code = 'ABCD2345';
const _url = 'https://invite.example.com';
final _now = DateTime.utc(2026, 12, 7, 12);
final _end = _now.add(const Duration(days: 3));

class _Store implements MembershipStore {
  MembershipSnapshot snapshot = const MembershipSnapshot(_member, null);

  @override
  Future<MembershipSnapshot> refresh() async => snapshot;

  @override
  Future<MembershipSnapshot> restore() async => snapshot;

  @override
  Future<MembershipSnapshot?> purchase(MembershipTerm term) async =>
      throw StateError('Invite redemption must not purchase a plan.');

  @override
  Future<List<MembershipOffer>> offers() async => const [];
}

class _Invites implements MembershipInvites {
  InviteReply statusReply = (result: InviteResult.inactive, expiresAt: null);
  VoidCallback? onRedeem;
  final codes = <String>[];

  @override
  Future<InviteReply> redeem(String appUserId, String code) async {
    expect(appUserId, _member);
    codes.add(code);
    onRedeem?.call();
    return (result: InviteResult.active, expiresAt: _end);
  }

  @override
  Future<InviteReply> status(String appUserId) async => statusReply;

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('invite entry supports Android releases and explicit iOS debug', () {
    for (final (platform, debug, web, url, enabled) in [
      (TargetPlatform.android, false, false, _url, true),
      (TargetPlatform.iOS, true, false, _url, true),
      (TargetPlatform.iOS, true, false, '', false),
      (TargetPlatform.iOS, false, false, _url, false),
      (TargetPlatform.android, true, true, _url, false),
      (TargetPlatform.windows, true, false, _url, false),
      (
        TargetPlatform.android,
        false,
        false,
        'http://invite.example.com',
        false,
      ),
    ]) {
      final gateway = HipInviteGateway.forPlatform(
        platform: platform,
        debug: debug,
        web: web,
        url: url,
      );
      expect(gateway != null, enabled, reason: '$platform $debug $web $url');
      gateway?.close();
    }
  });

  test('uses the HipLab anonymous ID on both invite routes', () async {
    final calls = <String>[];
    final gateway = HipInviteGateway(
      Uri.parse('$_url/v1'),
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        expect(request.followRedirects, isFalse);
        expect(request.headers['X-App'], 'hip');
        expect(request.headers['Authorization'], 'Bearer rc:$_member');
        if (request.method == 'POST') {
          expect(jsonDecode(request.body), {'code': _code});
          return http.Response('{"status":"pending"}', 202);
        }
        return http.Response(
          jsonEncode({'status': 'active', 'expiresAt': _end.toIso8601String()}),
          200,
        );
      }),
    );
    addTearDown(gateway.close);
    expect((await gateway.redeem(_member, _code)).result, InviteResult.pending);
    expect(await gateway.status(_member), (
      result: InviteResult.active,
      expiresAt: _end,
    ));
    expect(calls, ['POST /v1/invites/redeem', 'GET /v1/invites/status']);
  });

  test('a verified store plan takes precedence over an RC promotion', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('purchases_flutter');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final timestamp = _now.toIso8601String();
    final expiry = _end.toIso8601String();
    final promo = {
      'identifier': 'premium',
      'isActive': true,
      'willRenew': false,
      'latestPurchaseDate': timestamp,
      'originalPurchaseDate': timestamp,
      'productIdentifier': 'rc_promo_premium',
      'isSandbox': false,
      'store': 'PROMOTIONAL',
      'expirationDate': expiry,
    };
    var signedStoreData = true;
    var refunded = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'isAnonymous' => true,
        'getAppUserID' => _member,
        'getCustomerInfo' => {
          'entitlements': {
            'all': {'premium': promo},
            'active': {'premium': promo},
            'verification': signedStoreData ? 'VERIFIED' : 'FAILED',
          },
          'allPurchaseDates': <String, String>{},
          'activeSubscriptions': ['hip_premium:monthly'],
          'allPurchasedProductIdentifiers': ['hip_premium:monthly'],
          'nonSubscriptionTransactions': [],
          'firstSeen': timestamp,
          'originalAppUserId': _member,
          'allExpirationDates': <String, String>{},
          'requestDate': timestamp,
          'subscriptionsByProductIdentifier': {
            'hip_premium:monthly': {
              'productIdentifier': 'hip_premium:monthly',
              'productPlanIdentifier': 'monthly',
              'purchaseDate': timestamp,
              'isSandbox': false,
              'isActive': true,
              'willRenew': true,
              'store': 'PLAY_STORE',
              'expiresDate': expiry,
              'refundedAt': refunded ? timestamp : null,
            },
          },
        },
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = HipRevenueCatStore('test-sdk-key');
    final paid = await store.refresh();
    expect(paid.term, MembershipTerm.monthly);
    expect(paid.promotional, isFalse);

    refunded = true;
    expect((await store.refresh()).promotional, isTrue);
    refunded = false;
    signedStoreData = false;
    expect((await store.refresh()).promotional, isTrue);
  });

  testWidgets('a verified invite is capped by its record and expires locally', (
    tester,
  ) async {
    var now = _now;
    final store = _Store()
      ..snapshot = MembershipSnapshot(
        _member,
        _end.add(const Duration(days: 1)),
        promotional: true,
      );
    final invites = _Invites()
      ..statusReply = (result: InviteResult.active, expiresAt: _end);
    final membership = HipMembership(store, now: () => now, invites: invites);
    addTearDown(membership.dispose);
    expect(await membership.refresh(), isTrue);
    expect(membership.inviteExpiresAt, _end);

    now = _end;
    await tester.pump(const Duration(days: 3));
    expect(membership.activeAppUserId, isNull);
    expect(membership.inviteExpiresAt, isNull);
  });

  testWidgets('untracked promotion is inactive and paid access uses no code', (
    tester,
  ) async {
    final store = _Store()
      ..snapshot = MembershipSnapshot(_member, _end, promotional: true);
    final invites = _Invites();
    final membership = HipMembership(store, now: () => _now, invites: invites);
    addTearDown(membership.dispose);
    expect(await membership.refresh(), isFalse);
    expect(membership.activeAppUserId, isNull);
    store.snapshot = const MembershipSnapshot(_member, null);
    expect(await membership.redeemInvite(_code), InviteResult.pending);
    expect(membership.activeAppUserId, isNull);

    store.snapshot = MembershipSnapshot(_member, _end);
    expect(await membership.redeemInvite(_code), InviteResult.alreadyMember);
    expect(invites.codes, [_code]);
    expect(membership.activeAppUserId, _member);
    expect(membership.inviteExpiresAt, isNull);
    membership.rejectPremium();
  });

  testWidgets('membership redeems a normalized code and shows its trial date', (
    tester,
  ) async {
    final store = _Store();
    final invites = _Invites()
      ..onRedeem = () {
        store.snapshot = MembershipSnapshot(_member, _end, promotional: true);
      };
    final membership = HipMembership(store, now: () => _now, invites: invites);
    addTearDown(membership.dispose);
    await tester.pumpWidget(
      MaterialApp(home: HipMembershipPage(membership: membership)),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('membership-invite-entry'));
    final input = find.byKey(const ValueKey('membership-invite-code'));
    final submit = find.byKey(const ValueKey('membership-invite-redeem'));
    await tester.tap(entry);
    await tester.pumpAndSettle();

    await tester.enterText(input, 'abc');
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(input, 'abcd-2345');
    await tester.pump();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(invites.codes, [_code]);
    expect(membership.activeAppUserId, _member);
    expect(input, findsNothing);
    expect(find.textContaining('Invite trial · Ends'), findsOneWidget);
    expect(find.byKey(const ValueKey('membership-manage')), findsNothing);
    membership.rejectPremium();
  });
}
