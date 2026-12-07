import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import '../control/hip_membership.dart';

typedef _Quote = ({
  MembershipOffer offer,
  rc.SubscriptionOption? option,
  rc.Package? package,
});

/// The store for HipLab's single anonymous RevenueCat identity.
class HipRevenueCatStore implements MembershipStore {
  HipRevenueCatStore([this.publicKey = defaultPublicKey]);

  static const defaultPublicKey = String.fromEnvironment('HIP_RC_ANDROID_KEY');
  static const iosPublicKey = String.fromEnvironment('HIP_RC_IOS_KEY');
  static const _playProduct = 'hip_premium';
  static const _iosMonthlyProduct = 'com.ugk.hipinterlude.premium.monthly';
  static const _iosAnnualProduct = 'com.ugk.hipinterlude.premium.annual';
  final String publicKey;
  bool get _usesAppStore => defaultTargetPlatform == TargetPlatform.iOS;
  Future<void>? _configuration;
  Map<MembershipTerm, _Quote> _quotes = const {};

  bool get isAvailable =>
      !kIsWeb &&
      (_usesAppStore || defaultTargetPlatform == TargetPlatform.android) &&
      publicKey.trim().isNotEmpty;

  Future<void> _configure() =>
      _configuration ??= _configureOnce().catchError((Object _) {
        _configuration = null;
        throw const MembershipStoreUnavailable();
      });

  Future<void> _configureOnce() async {
    if (!isAvailable) throw const MembershipStoreUnavailable();
    await rc.Purchases.setLogLevel(rc.LogLevel.warn);
    await rc.Purchases.configure(
      rc.PurchasesConfiguration(publicKey.trim())
        ..entitlementVerificationMode =
            rc.EntitlementVerificationMode.informational
        ..automaticDeviceIdentifierCollectionEnabled = false,
    );
  }

  Future<T> _withStore<T>(Future<T> Function() action) async {
    await _configure();
    try {
      return await action();
    } on Object {
      throw const MembershipStoreUnavailable();
    }
  }

  Future<String> _anonymousUserId() async {
    if (!await rc.Purchases.isAnonymous) {
      throw const MembershipStoreUnavailable();
    }
    final uid = await rc.Purchases.appUserID;
    if (uid.trim().isEmpty) throw const MembershipStoreUnavailable();
    return uid;
  }

  Future<MembershipSnapshot> _snapshot(String uid, rc.CustomerInfo info) async {
    if (await _anonymousUserId() != uid) {
      throw const MembershipStoreUnavailable();
    }
    final entitlement = info.entitlements.active['premium'];
    if (entitlement == null || !entitlement.isActive) {
      return MembershipSnapshot(uid, null);
    }
    final expiry = entitlement.expirationDate;
    final end = expiry == null ? null : DateTime.tryParse(expiry);
    if (entitlement.store == rc.Store.promotional) {
      // The membership controller checks this candidate against the
      // gateway's invite record before publishing access for this RC ID.
      return _paidSubscription(uid, info) ??
          MembershipSnapshot(uid, end, promotional: true);
    }
    if (entitlement.store !=
            (_usesAppStore ? rc.Store.appStore : rc.Store.playStore) ||
        !_verified(entitlement.verification)) {
      return MembershipSnapshot(uid, null);
    }
    return MembershipSnapshot(
      uid,
      end,
      latestPurchaseAt: DateTime.tryParse(entitlement.latestPurchaseDate),
      term: _usesAppStore
          ? switch (entitlement.productIdentifier) {
              _iosMonthlyProduct => MembershipTerm.monthly,
              _iosAnnualProduct => MembershipTerm.annual,
              _ => null,
            }
          : switch (entitlement.productPlanIdentifier) {
              'monthly' => MembershipTerm.monthly,
              'annual' => MembershipTerm.annual,
              _ => null,
            },
      willRenew: entitlement.willRenew,
      isTrial: entitlement.periodType == rc.PeriodType.trial,
    );
  }

  static bool _verified(rc.VerificationResult result) =>
      result == rc.VerificationResult.verified ||
      result == rc.VerificationResult.verifiedOnDevice;

  MembershipSnapshot? _paidSubscription(String uid, rc.CustomerInfo info) {
    if (!_verified(info.entitlements.verification)) return null;
    // RevenueCat can select the promotion as the active entitlement when a
    // store subscription is also present. Keep a verified HipLab plan first.
    MembershipSnapshot? paid;
    for (final purchase in info.subscriptionsByProductIdentifier.values) {
      if (!purchase.isActive ||
          purchase.refundedAt != null ||
          purchase.store !=
              (_usesAppStore ? rc.Store.appStore : rc.Store.playStore)) {
        continue;
      }
      final term = _usesAppStore
          ? switch (purchase.productIdentifier) {
              _iosMonthlyProduct => MembershipTerm.monthly,
              _iosAnnualProduct => MembershipTerm.annual,
              _ => null,
            }
          : switch ((
              purchase.productIdentifier,
              purchase.productPlanIdentifier,
            )) {
              (_playProduct, 'monthly') ||
              (
                'hip_premium:monthly',
                'monthly' || null,
              ) => MembershipTerm.monthly,
              (_playProduct, 'annual') ||
              ('hip_premium:annual', 'annual' || null) => MembershipTerm.annual,
              _ => null,
            };
      final expiry = DateTime.tryParse(purchase.expiresDate ?? '');
      final grace = DateTime.tryParse(purchase.gracePeriodExpiresDate ?? '');
      final end = grace != null && (expiry == null || grace.isAfter(expiry))
          ? grace
          : expiry;
      if (term == null ||
          end == null ||
          (paid != null && !end.isAfter(paid.expiresAt!))) {
        continue;
      }
      paid = MembershipSnapshot(
        uid,
        end,
        latestPurchaseAt: DateTime.tryParse(purchase.purchaseDate),
        term: term,
        willRenew: purchase.willRenew,
        isTrial: purchase.periodType == rc.PeriodType.trial,
      );
    }
    return paid;
  }

  @override
  Future<MembershipSnapshot> refresh() => _withStore(() async {
    final uid = await _anonymousUserId();
    await rc.Purchases.invalidateCustomerInfoCache();
    return _snapshot(uid, await rc.Purchases.getCustomerInfo());
  });

  @override
  Future<List<MembershipOffer>> offers() => _withStore(() async {
    _quotes = const {};
    _quotes = await _loadQuotes();
    return List.unmodifiable(_quotes.values.map((quote) => quote.offer));
  });

  Future<Map<MembershipTerm, _Quote>> _loadQuotes() async {
    // RevenueCat's offering is cached during the app session. Query Play
    // for this subscription product before treating the store as reachable.
    if (!_usesAppStore &&
        (await rc.Purchases.getProducts([_playProduct])).isEmpty) {
      return const {};
    }
    final offering = (await rc.Purchases.getOfferings()).current;
    if (offering == null || offering.identifier != 'default') return const {};
    final quotes = <MembershipTerm, _Quote>{};
    for (final (term, packageId, trialDays) in const [
      (MembershipTerm.monthly, r'$rc_monthly', 3),
      (MembershipTerm.annual, r'$rc_annual', 7),
    ]) {
      final package = offering.getPackage(packageId);
      if (package == null) continue;
      final quote = _usesAppStore
          ? await _appStoreQuote(package, term, trialDays)
          : _quote(package.storeProduct, term, trialDays);
      if (quote != null) quotes[term] = quote;
    }
    return quotes;
  }

  _Quote? _quote(rc.StoreProduct product, MembershipTerm term, int trialDays) {
    final options =
        product.subscriptionOptions ?? const <rc.SubscriptionOption>[];
    final bases = options
        .where(
          (option) =>
              option.isBasePlan &&
              !option.isPrepaid &&
              option.installmentsInfo == null &&
              _matchesTerm(option.billingPeriod?.iso8601, term),
        )
        .toList();
    if (bases.length != 1) return null;
    final base = bases.single;
    final full = base.fullPricePhase;
    if (full == null ||
        full.recurrenceMode != rc.RecurrenceMode.infiniteRecurring ||
        !_matchesTerm(full.billingPeriod?.iso8601, term) ||
        full.price.amountMicros <= 0 ||
        full.price.formatted.isEmpty ||
        full.price.currencyCode.isEmpty) {
      return null;
    }

    // Use the exact option supplied by Play. The Play trial must be configured
    // with Play-managed eligibility. Developer-determined offers are excluded
    // from automatic selection by tagging them rc-ignore-offer in Play.
    final preferred = product.defaultOption;
    final trial = options
        .where(
          (option) =>
              option.id == preferred?.id &&
              option.storeProductId == base.storeProductId &&
              option.productId == base.productId &&
              _isTrial(option, full, trialDays),
        )
        .firstOrNull;
    final price = full.price.amountMicros / 1000000;
    return (
      offer: MembershipOffer(
        term: term,
        price: price,
        currency: full.price.currencyCode,
        localizedPrice: full.price.formatted,
        localizedMonthlyPrice:
            product.price == price &&
                product.currencyCode == full.price.currencyCode
            ? product.pricePerMonthString
            : null,
        trialDays: trial == null ? null : trialDays,
      ),
      option: trial ?? base,
      package: null,
    );
  }

  Future<_Quote?> _appStoreQuote(
    rc.Package package,
    MembershipTerm term,
    int trialDays,
  ) async {
    final product = package.storeProduct;
    final expectedId = switch (term) {
      MembershipTerm.monthly => _iosMonthlyProduct,
      MembershipTerm.annual => _iosAnnualProduct,
    };
    if (product.identifier != expectedId ||
        !_matchesTerm(product.subscriptionPeriod, term) ||
        !product.price.isFinite ||
        product.price <= 0 ||
        product.priceString.isEmpty ||
        product.currencyCode.isEmpty) {
      return null;
    }
    final intro = product.introductoryPrice;
    var eligible = false;
    if (intro != null &&
        intro.price == 0 &&
        intro.cycles == 1 &&
        (intro.period == 'P${trialDays}D' ||
            (trialDays == 7 && intro.period == 'P1W'))) {
      try {
        final status =
            await rc.Purchases.checkTrialOrIntroductoryPriceEligibility([
              product.identifier,
            ]);
        eligible =
            status[product.identifier]?.status ==
            rc.IntroEligibilityStatus.introEligibilityStatusEligible;
      } on Exception {
        // An unknown eligibility must never promise a trial.
      }
    }
    return (
      offer: MembershipOffer(
        term: term,
        price: product.price,
        currency: product.currencyCode,
        localizedPrice: product.priceString,
        localizedMonthlyPrice: product.pricePerMonthString,
        trialDays: eligible ? trialDays : null,
      ),
      option: null,
      package: package,
    );
  }

  bool _matchesTerm(String? period, MembershipTerm term) => switch (term) {
    MembershipTerm.monthly => period == 'P1M',
    MembershipTerm.annual => period == 'P1Y' || period == 'P12M',
  };

  bool _isTrial(rc.SubscriptionOption option, rc.PricingPhase full, int days) {
    final free = option.freePhase;
    if (free == null ||
        option.isBasePlan ||
        option.isPrepaid ||
        option.installmentsInfo != null ||
        option.introPhase != null ||
        option.tags.contains('rc-ignore-offer') ||
        option.tags.contains('rc-customer-center') ||
        option.pricingPhases.length != 2 ||
        option.pricingPhases.first != free ||
        option.pricingPhases.last != option.fullPricePhase ||
        free.price.amountMicros != 0 ||
        free.price.currencyCode != full.price.currencyCode ||
        option.fullPricePhase != full) {
      return false;
    }
    final period = free.billingPeriod?.iso8601;
    final singlePhase = switch (free.recurrenceMode) {
      rc.RecurrenceMode.finiteRecurring => free.billingCycleCount == 1,
      rc.RecurrenceMode.nonRecurring => (free.billingCycleCount ?? 0) == 0,
      _ => false,
    };
    return singlePhase &&
        (period == 'P${days}D' || days == 7 && period == 'P1W');
  }

  @override
  Future<MembershipSnapshot?> purchase(MembershipTerm term) =>
      _withStore(() async {
        final shown = _quotes[term];
        final uid = await _anonymousUserId();
        final current = (await _loadQuotes())[term];
        if (shown == null ||
            current == null ||
            shown.option != current.option ||
            (_usesAppStore &&
                (shown.package != current.package ||
                    shown.offer.trialDays != current.offer.trialDays))) {
          // Ask the paywall to reload when pricing or eligibility has changed.
          throw const MembershipStoreUnavailable();
        }
        try {
          final result = await rc.Purchases.purchase(
            _usesAppStore
                ? rc.PurchaseParams.package(current.package!)
                : rc.PurchaseParams.subscriptionOption(current.option!),
          );
          return _snapshot(uid, result.customerInfo);
        } on PlatformException catch (error) {
          if (rc.PurchasesErrorHelper.getErrorCode(error) ==
              rc.PurchasesErrorCode.purchaseCancelledError) {
            return null;
          }
          rethrow;
        }
      });

  @override
  Future<MembershipSnapshot> restore() => _withStore(() async {
    final uid = await _anonymousUserId();
    return _snapshot(uid, await rc.Purchases.restorePurchases());
  });
}

class MembershipStoreUnavailable implements Exception {
  const MembershipStoreUnavailable();
}
