import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/ugk_trainer_runtime.dart'
    show
        PoseHubActionLibrary,
        PoseHubCatalogChannel,
        PoseHubCatalogStore,
        PoseHubCatalogHttpClient,
        PoseHubCatalogHttpResponse,
        PoseHubCatalogProgressHttpClient,
        PoseHubCatalogUpdateConfig,
        PoseHubCatalogUpdateEvent,
        PoseHubCatalogUpdateOutcome,
        PoseHubCatalogUpdater,
        createPoseHubCatalogFileStore,
        createPoseHubCatalogHttpClient,
        readVerifiedPoseHubCatalog,
        poseHubPackVersionOf;

const hipBundledPoseHubPack = 'r2-v40';
const hipBundledPoseHubCatalogSha256 =
    '46f43086451154ce860825a399d2be8aa4f9c90582098de97f1e1f1a7ff85172';

/// Action-library hot update (SDK `PoseHubCatalogUpdater`).
///
/// Checks the channel pointer once per launch and again on resume once a day
/// has passed. The SDK atomically activates a newer catalogue after its
/// display assets have all been verified.
///
/// The channel is fixed at build time: `--dart-define=POSEHUB_CATALOG_CHANNEL=
/// dev|beta|stable`, defaulting to `stable`.
class PoseHubCatalogUpdates with WidgetsBindingObserver {
  PoseHubCatalogUpdates._(this.updater, this._http) {
    _transferEvents = updater.displayProgress.listen((event) {
      // The SDK has saved the files. The app still has to publish its view.
      if (event.phase != coach.PoseHubDisplayUpdatePhase.completed) {
        _show(event);
      }
    });
    _catalogEvents = updater.catalogChanges.listen((catalog) {
      if (activateCatalog != null) _pendingCatalog = catalog;
    });
  }

  static const channelName = String.fromEnvironment(
    'POSEHUB_CATALOG_CHANNEL',
    defaultValue: 'stable',
  );

  static PoseHubCatalogChannel get channel =>
      PoseHubCatalogChannel.values.firstWhere(
        (c) => c.name == channelName,
        orElse: () => PoseHubCatalogChannel.stable,
      );

  static PoseHubCatalogUpdateConfig get buildConfig =>
      PoseHubCatalogUpdateConfig(channel: channel);

  final PoseHubCatalogUpdater updater;
  final _DisplayUpdateHttp _http;
  late final StreamSubscription<coach.PoseHubDisplayUpdateProgress>
  _transferEvents;
  late final StreamSubscription<coach.PoseHubAppTestCatalog> _catalogEvents;
  final _display =
      StreamController<coach.PoseHubDisplayUpdateProgress>.broadcast();
  final _activated =
      StreamController<({String version, int count})>.broadcast();
  coach.PoseHubDisplayUpdateProgress? _latest;
  coach.PoseHubAppTestCatalog? _pendingCatalog;
  PoseHubCatalogUpdateEvent? _failure;

  Future<void> Function(coach.PoseHubAppTestCatalog)? activateCatalog;
  Stream<coach.PoseHubDisplayUpdateProgress> get displayProgress =>
      _display.stream;
  Stream<({String version, int count})> get activations => _activated.stream;

  /// The verified cache opened by [start]; null when updates are disabled.
  static PoseHubCatalogStore? activeStore;

  /// Opens the verified cache before the first catalogue load. The UI calls
  /// [onAppReady] after its dialog host has subscribed to the update stream.
  /// Returns null on web or when the support directory is unavailable.
  static Future<PoseHubCatalogUpdates?> start({
    void Function(PoseHubCatalogUpdateEvent event)? onEvent,
    void Function(PoseHubCatalogUpdateOutcome outcome)? onOutcome,
    PoseHubCatalogStore? store,
    PoseHubCatalogHttpClient? http,
    String? assetRootDirectory,
    Future<coach.PoseHubAppTestCatalog> Function()? loadLocal,
  }) async {
    if (kIsWeb && store == null) return null;
    try {
      final resolved =
          store ??
          createPoseHubCatalogFileStore(
            '${(await getApplicationSupportDirectory()).path}/posehub-display-catalog',
          );
      PoseHubActionLibrary.useVerifiedCache(resolved);
      activeStore = resolved;
      final config = buildConfig;
      final client = _DisplayUpdateHttp(
        http ?? createPoseHubCatalogHttpClient(),
        config.pointerUri,
      );
      late final PoseHubCatalogUpdates updates;
      updates = PoseHubCatalogUpdates._(
        PoseHubCatalogUpdater.withPersistentAssets(
          config: config,
          store: resolved,
          http: client,
          assetRootDirectory: assetRootDirectory,
          loadLocal: loadLocal,
          onEvent: (event) {
            if (event.name == PoseHubCatalogUpdateEvent.failed ||
                event.name == PoseHubCatalogUpdateEvent.blocked) {
              updates._failure = event;
            }
            onEvent?.call(event);
          },
        ),
        client,
      );
      updates._onOutcome = onOutcome;
      WidgetsBinding.instance.addObserver(updates);
      return updates;
    } on Object catch (error) {
      debugPrint('PoseHub catalogue updates disabled: $error');
      return null;
    }
  }

  void Function(PoseHubCatalogUpdateOutcome outcome)? _onOutcome;

  Future<PoseHubCatalogUpdateOutcome>? _running;

  void _check() => unawaited(_run(updater.maybeCheck));

  Future<PoseHubCatalogUpdateOutcome> checkNow() => _run(updater.checkNow);

  Future<PoseHubCatalogUpdateOutcome> _run(
    Future<PoseHubCatalogUpdateOutcome> Function() check,
  ) => _running ??= _finish(check).whenComplete(() {
    _running = null;
  });

  Future<PoseHubCatalogUpdateOutcome> _finish(
    Future<PoseHubCatalogUpdateOutcome> Function() check,
  ) async {
    final pointerBefore = _http.pointerRequests;
    final payloadBefore = _http.payloadRequests;
    final bytesBefore = _http.payloadBytes;
    _failure = null;
    final outcome = await _checkAndActivate(check);
    if (outcome != PoseHubCatalogUpdateOutcome.throttled) {
      debugPrint(
        'PoseHubDisplayUpdate outcome=${outcome.name} '
        'pointerRequests=${_http.pointerRequests - pointerBefore} '
        'payloadRequests=${_http.payloadRequests - payloadBefore} '
        'payloadBytes=${_http.payloadBytes - bytesBefore}',
      );
    }
    if (_disposed) return outcome;
    _onOutcome?.call(outcome);
    return outcome;
  }

  Future<PoseHubCatalogUpdateOutcome> _checkAndActivate(
    Future<PoseHubCatalogUpdateOutcome> Function() check,
  ) async {
    try {
      final activate = activateCatalog;
      var catalog = _pendingCatalog;
      final outcome = catalog == null
          ? await check()
          : PoseHubCatalogUpdateOutcome.updated;
      if (_disposed) return outcome;
      if (outcome == PoseHubCatalogUpdateOutcome.updated) {
        if (activate != null) {
          catalog =
              _pendingCatalog ??
              await readVerifiedPoseHubCatalog(updater.store);
          if (catalog == null) {
            throw StateError('The verified action catalog could not be read.');
          }
          _pendingCatalog = catalog;
          await activate(catalog);
          if (_disposed) return outcome;
          _pendingCatalog = null;
          PoseHubActionLibrary.resetForNextSession();
          _finishDisplay(coach.PoseHubDisplayUpdatePhase.completed);
          _activated.add((
            version: poseHubPackVersionOf(catalog),
            count: catalog.allActions.length,
          ));
        } else {
          PoseHubActionLibrary.resetForNextSession();
          _finishDisplay(coach.PoseHubDisplayUpdatePhase.completed);
        }
      } else if (outcome == PoseHubCatalogUpdateOutcome.failed ||
          outcome == PoseHubCatalogUpdateOutcome.blocked) {
        if (_latest?.phase != coach.PoseHubDisplayUpdatePhase.failed) {
          _finishDisplay(
            coach.PoseHubDisplayUpdatePhase.failed,
            version: _failure?.pack,
            error: _failure?.reason,
          );
        }
      } else if (outcome != PoseHubCatalogUpdateOutcome.throttled &&
          _latest != null) {
        _finishDisplay(coach.PoseHubDisplayUpdatePhase.completed);
      }
      return outcome;
    } catch (error) {
      debugPrint('PoseHub catalogue could not be applied to HipLab: $error');
      _finishDisplay(coach.PoseHubDisplayUpdatePhase.failed, error: '$error');
      return PoseHubCatalogUpdateOutcome.failed;
    }
  }

  void _show(coach.PoseHubDisplayUpdateProgress event) {
    if (_disposed) return;
    _latest = event;
    _display.add(event);
  }

  void _finishDisplay(
    coach.PoseHubDisplayUpdatePhase phase, {
    String? version,
    String? error,
  }) {
    final previous = _latest;
    _show(
      coach.PoseHubDisplayUpdateProgress(
        phase: phase,
        version: version ?? previous?.version ?? '',
        totalFiles: previous?.totalFiles ?? 0,
        completedFiles: previous?.completedFiles ?? 0,
        totalBytes: previous?.totalBytes ?? 0,
        receivedBytes: previous?.receivedBytes ?? 0,
        totalsKnown: previous?.totalsKnown ?? false,
        error: error,
      ),
    );
    if (phase == coach.PoseHubDisplayUpdatePhase.completed) _latest = null;
  }

  bool _disposed = false;
  bool _appReady = false;

  void onAppReady() {
    if (_appReady || _disposed) return;
    _appReady = true;
    _check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_appReady && state == AppLifecycleState.resumed) _check();
  }

  void dispose() {
    _disposed = true;
    activateCatalog = null;
    unawaited(_transferEvents.cancel());
    unawaited(_catalogEvents.cancel());
    unawaited(_display.close());
    unawaited(_activated.close());
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// Tracks requests in the display updater only. Training downloads use the
/// SDK's separate, on-demand media and voice repositories.
class _DisplayUpdateHttp implements PoseHubCatalogProgressHttpClient {
  _DisplayUpdateHttp(this.client, this.pointer);

  final PoseHubCatalogHttpClient client;
  final Uri pointer;
  int pointerRequests = 0;
  int payloadRequests = 0;
  int payloadBytes = 0;

  @override
  Future<PoseHubCatalogHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const {},
    int maxBytes = 64 * 1024 * 1024,
  }) =>
      _count(uri, () => client.get(uri, headers: headers, maxBytes: maxBytes));

  @override
  Future<PoseHubCatalogHttpResponse> getWithProgress(
    Uri uri, {
    required Map<String, String> headers,
    required int maxBytes,
    required void Function(int receivedBytes) onBytes,
  }) => _count(uri, () async {
    final delegate = client;
    if (delegate is PoseHubCatalogProgressHttpClient) {
      return delegate.getWithProgress(
        uri,
        headers: headers,
        maxBytes: maxBytes,
        onBytes: onBytes,
      );
    }
    final response = await delegate.get(
      uri,
      headers: headers,
      maxBytes: maxBytes,
    );
    if (response.statusCode == 200) onBytes(response.body.length);
    return response;
  });

  Future<PoseHubCatalogHttpResponse> _count(
    Uri uri,
    Future<PoseHubCatalogHttpResponse> Function() request,
  ) async {
    final isPointer = uri == pointer;
    if (isPointer) {
      pointerRequests++;
    } else {
      payloadRequests++;
    }
    final response = await request();
    if (!isPointer && response.statusCode == 200) {
      payloadBytes += response.body.length;
    }
    return response;
  }
}

/// A 64-hex revision for the catalogue in use: the audited SHA for the
/// bundled baseline, else a content digest of the verified cached catalogue.
String poseHubCatalogRevisionOf(coach.PoseHubAppTestCatalog catalog) {
  if (poseHubPackVersionOf(catalog) == hipBundledPoseHubPack) {
    return hipBundledPoseHubCatalogSha256;
  }
  return coach.sha256Hex(utf8.encode(jsonEncode(catalog.raw)));
}
