import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/ugk_trainer_runtime.dart'
    show
        PoseHubActionLibrary,
        PoseHubCatalogChannel,
        PoseHubCatalogStore,
        PoseHubCatalogHttpClient,
        PoseHubCatalogUpdateConfig,
        PoseHubCatalogUpdateController,
        PoseHubCatalogUpdateOutcome,
        PoseHubCatalogUpdater,
        createPoseHubCatalogFileStore,
        createPoseHubCatalogHttpClient,
        poseHubPackVersionOf;

const hipBundledPoseHubPack = 'r2-v44';
const hipBundledPoseHubCatalogSha256 =
    'aebb8ff664054fe9e0247d76cdb070ab7dcfa9866be0f8be6b1bb843284a8317';

/// Opens HipLab's existing verified catalog cache and configures the SDK for
/// the catalog channel selected when building this app.
class PoseHubCatalogUpdates {
  PoseHubCatalogUpdates._(
    this.updater,
    void Function(PoseHubCatalogUpdateOutcome)? onOutcome,
  ) {
    controller = PoseHubCatalogUpdateController(
      updater: updater,
      activateCatalog: (catalog) async {
        await activateCatalog?.call(catalog);
      },
      onOutcome: onOutcome,
    );
  }

  static const channelName = String.fromEnvironment(
    'POSEHUB_CATALOG_CHANNEL',
    defaultValue: 'stable',
  );

  static PoseHubCatalogUpdateConfig get buildConfig =>
      PoseHubCatalogUpdateConfig(
        channel: PoseHubCatalogChannel.values.firstWhere(
          (channel) => channel.name == channelName,
          orElse: () => PoseHubCatalogChannel.stable,
        ),
      );

  final PoseHubCatalogUpdater updater;
  late final PoseHubCatalogUpdateController controller;
  Future<void> Function(coach.PoseHubAppTestCatalog)? activateCatalog;

  /// The verified cache opened by [start]; null when updates are disabled.
  static PoseHubCatalogStore? activeStore;

  /// Opens the cache before the first catalog load. The SDK presenter starts
  /// update checks after HipLab has loaded its initial content.
  static Future<PoseHubCatalogUpdates?> start({
    void Function(PoseHubCatalogUpdateOutcome)? onOutcome,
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
      final updater = PoseHubCatalogUpdater.withPersistentAssets(
        config: buildConfig,
        store: resolved,
        http: http ?? createPoseHubCatalogHttpClient(),
        assetRootDirectory: assetRootDirectory,
        loadLocal: loadLocal,
      );
      PoseHubActionLibrary.useVerifiedCache(resolved);
      activeStore = resolved;
      return PoseHubCatalogUpdates._(updater, onOutcome);
    } on Object catch (error) {
      debugPrint('PoseHub catalogue updates disabled: $error');
      return null;
    }
  }

  Future<void> dispose() => controller.dispose();
}

/// A 64-hex revision for the catalogue in use: the audited SHA for the
/// bundled baseline, else a content digest of the verified cached catalogue.
String poseHubCatalogRevisionOf(coach.PoseHubAppTestCatalog catalog) {
  if (poseHubPackVersionOf(catalog) == hipBundledPoseHubPack) {
    return hipBundledPoseHubCatalogSha256;
  }
  return coach.sha256Hex(utf8.encode(jsonEncode(catalog.raw)));
}
