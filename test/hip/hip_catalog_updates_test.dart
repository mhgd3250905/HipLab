import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/control/hip_store.dart';
import 'package:hiplab/hip/data/hip_public_catalog.dart';
import 'package:hiplab/hip/data/hip_public_media.dart';
import 'package:hiplab/hip/data/hip_shared_library.dart';
import 'package:hiplab/hip/data/posehub_catalog_updates.dart';
import 'package:hiplab/hip/ui/hip_app.dart';
import 'package:hiplab/hip/ui/library/action_filter.dart' show ActionCard;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/ugk_trainer_runtime.dart' as trainer;

import 'hip_domain_test.dart' show loadContent, MemoryStorage;
import 'home_nav.dart' show openPractice;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'r2-v46 wins over a verified r2-v44 cache and a corrupt newer cache',
    () async {
      final bundled = await loadHipBundledPublicCatalog();
      final semantics = await File(hipPublicSemanticsAsset).readAsBytes();
      final store = trainer.MemoryPoseHubCatalogStore();
      Future<void> seed(String pack, {bool corrupt = false}) async {
        final bytes = utf8.encode(jsonEncode({...bundled.raw, 'pack': pack}));
        await store.writeAtomic(
          'current.json',
          utf8.encode(
            jsonEncode({
              'pack': pack,
              'catalog_bytes': bytes.length,
              'catalog_sha256': coach.sha256Hex(bytes),
            }),
          ),
        );
        await store.writeAtomic(
          'packs/$pack/catalog.json',
          corrupt ? [0] : bytes,
        );
        await store.writeAtomic('packs/$pack/semantic.json', semantics);
      }

      expect(
        PoseHubCatalogUpdates.buildConfig.channel,
        trainer.PoseHubCatalogChannel.stable,
      );
      await seed('r2-v44');
      expect(
        trainer.poseHubPackVersionOf(
          (await trainer.readVerifiedPoseHubCatalog(store))!,
        ),
        'r2-v44',
      );
      expect(
        trainer.poseHubPackVersionOf(
          await loadHipPublicCatalog(verifiedCache: store),
        ),
        'r2-v46',
      );
      await seed('r2-v47', corrupt: true);
      expect(await trainer.readVerifiedPoseHubCatalog(store), isNull);
      expect(
        trainer.poseHubPackVersionOf(
          await loadHipPublicCatalog(verifiedCache: store),
        ),
        'r2-v46',
      );
    },
  );

  test('r2-v46 updates display assets once and relaunch reuses them', () async {
    final directory = await Directory('.dart_tool').createTemp('posehub-test-');
    addTearDown(() async {
      trainer.PoseHubActionLibrary.useVerifiedCache(null);
      PoseHubCatalogUpdates.activeStore = null;
      await directory.delete(recursive: true);
    });
    trainer.PoseHubCatalogStore openStore() =>
        trainer.createPoseHubCatalogFileStore('${directory.path}/catalog');

    final bundledBytes = await File(hipPublicCatalogAsset).readAsBytes();
    final semanticsBytes = await File(hipPublicSemanticsAsset).readAsBytes();
    final bundled = coach.PoseHubAppTestCatalog.fromBytes(
      bundledBytes,
      semanticCatalogBytes: semanticsBytes,
    );
    const pack = 'r2-v46';
    expect(trainer.poseHubPackVersionOf(bundled), pack);
    expect(hipBundledPoseHubPack, pack);
    expect(hipBundledPoseHubPack, trainer.PoseHubActionLibrary.packVersion);
    expect(coach.sha256Hex(bundledBytes), hipBundledPoseHubCatalogSha256);

    // The server fixture serves the artwork HipLab ships for its own actions.
    final actions = bundled.allActions
        .where((action) => HipPublicMedia.coverAssetFor(action.id) != null)
        .toList();
    final media = actions.expand((action) => action.allMediaFiles);
    final fixture = {
      ...bundled.raw,
      'actions': actions.map((action) => action.raw).toList(),
      'totalCount': actions.length,
      'readyCount': actions.length,
      'pendingCount': 0,
      'trainingSemantics': {
        ...bundled.raw['trainingSemantics'] as Map<String, Object?>,
        'definitionCompleteCount': actions.length,
        'definitionCompleteIds': actions.map((action) => action.id).toList(),
        'incompleteActionIds': const <String>[],
      },
      'mediaDistribution': {
        ...bundled.raw['mediaDistribution'] as Map<String, Object?>,
        'mediaFiles': media.length,
        'mediaBytes': media.fold(0, (bytes, file) => bytes + file.bytes),
      },
    };
    final catalogBytes = utf8.encode(jsonEncode(fixture));
    final published = coach.PoseHubAppTestCatalog.fromBytes(
      catalogBytes,
      semanticCatalogBytes: semanticsBytes,
    );
    final previous = coach.PoseHubAppTestCatalog.fromBytes(
      utf8.encode(jsonEncode({...fixture, 'pack': 'r2-v44'})),
      semanticCatalogBytes: semanticsBytes,
    );
    final pointer = PoseHubCatalogUpdates.buildConfig.pointerUri;
    final catalog = pointer.resolve('../$pack/catalog.json');
    final mediaBase = trainer.PoseHubActionLibrary.mediaBaseUriFor(published);
    final artwork = {
      for (final action in published.allActions) ...{
        action.cover.resolve(mediaBase): HipPublicMedia.coverAssetFor(
          action.id,
        )!,
        action.thumbnail.resolve(mediaBase): HipPublicMedia.thumbnailAssetFor(
          action.id,
        )!,
      },
    };
    final http = _CatalogFixtureHttp(pointer, {
      pointer: () async => utf8.encode(
        jsonEncode({
          'schema': 1,
          'pack': pack,
          'catalog': catalog.toString(),
          'catalog_bytes': catalogBytes.length,
          'catalog_sha256': coach.sha256Hex(catalogBytes),
          'min_sdk': '0.8.0',
          'published_at': '2026-11-18T11:35:15+08:00',
        }),
      ),
      catalog: () async => catalogBytes,
      catalog.resolve(published.semanticCatalogFile.path): () async =>
          semanticsBytes,
      for (final entry in artwork.entries)
        entry.key: () => File(entry.value).readAsBytes(),
    });

    Future<PoseHubCatalogUpdates> launch() async {
      final store = openStore();
      return (await PoseHubCatalogUpdates.start(
        store: store,
        http: http,
        assetRootDirectory: directory.path,
        loadLocal: () async =>
            await trainer.readVerifiedPoseHubCatalog(store) ?? previous,
      ))!;
    }

    final first = await launch();
    final progress = <coach.PoseHubDisplayUpdateProgress>[];
    final changes = <coach.PoseHubAppTestCatalog>[];
    final progressSub = first.updater.displayProgress.listen(progress.add);
    final changesSub = first.updater.catalogChanges.listen(changes.add);
    try {
      expect(
        await first.controller.checkNow(),
        trainer.PoseHubCatalogUpdateOutcome.updated,
      );
    } finally {
      await progressSub.cancel();
      await changesSub.cancel();
      await first.dispose();
    }
    expect(progress.first.phase, coach.PoseHubDisplayUpdatePhase.downloading);
    expect(progress.last.phase, coach.PoseHubDisplayUpdatePhase.completed);
    expect(progress.last.completedFiles, artwork.length + 2);
    expect(progress.last.receivedBytes, progress.last.totalBytes);
    expect(changes.map(trainer.poseHubPackVersionOf), [pack]);

    final firstRequests = http.requests.toList();
    expect(firstRequests, containsAll([pointer, catalog, ...artwork.keys]));
    expect(firstRequests, hasLength(artwork.length + 3));
    expect(firstRequests.where((uri) => uri.path.endsWith('.mp4')), isEmpty);
    expect(firstRequests.where((uri) => uri.path.endsWith('.m4a')), isEmpty);

    final active = (await trainer.readVerifiedPoseHubCatalog(openStore()))!;
    expect(trainer.poseHubPackVersionOf(active), pack);
    final action = active.tryGet('s-pigeon')!;
    final cache = trainer.PoseHubImageCache(
      rootDirectory: directory.path,
      loadBytes: (_, _) => throw StateError('Display file was not persisted'),
    );
    final firstFrame = await cache.ensureFile(
      action.cover,
      mediaBaseUri: mediaBase,
    );
    expect(
      coach.sha256Hex(await File.fromUri(firstFrame).readAsBytes()),
      action.cover.sha256,
    );

    http.requests.clear();
    final second = await launch();
    progress.clear();
    final secondProgress = second.updater.displayProgress.listen(progress.add);
    try {
      expect(
        await second.controller.checkNow(),
        trainer.PoseHubCatalogUpdateOutcome.notModified,
      );
    } finally {
      await secondProgress.cancel();
      await second.dispose();
    }
    expect(http.requests, [pointer]);
    expect(progress, isEmpty);
  });

  testWidgets('startup dialog reports a failed display update and can retry', (
    tester,
  ) async {
    final pointer = PoseHubCatalogUpdates.buildConfig.pointerUri;
    final downloadStarted = Completer<void>();
    final interruptDownload = Completer<void>();
    const nextPack = 'r2-v47';
    var hasNewerVersion = true;
    final situation = (await tester.runAsync(() async {
      final root = await Directory('.dart_tool').createTemp('posehub-dialog-');
      final bytes = await File(hipPublicCatalogAsset).readAsBytes();
      final baseline = await loadHipBundledPublicCatalog();
      final nextCatalog = pointer.resolve('../$nextPack/catalog.json');
      final http = _CatalogFixtureHttp(pointer, {
        pointer: () async {
          final pack = hasNewerVersion ? nextPack : hipBundledPoseHubPack;
          return utf8.encode(
            jsonEncode({
              'schema': 1,
              'pack': pack,
              'catalog': pointer.resolve('../$pack/catalog.json').toString(),
              'catalog_bytes': bytes.length,
              'catalog_sha256': coach.sha256Hex(bytes),
              'min_sdk': '0.8.0',
              'published_at': '2026-11-18T11:35:15+08:00',
            }),
          );
        },
        nextCatalog: () async {
          downloadStarted.complete();
          await interruptDownload.future;
          throw const SocketException('fixture transfer interrupted');
        },
      });
      final store = trainer.MemoryPoseHubCatalogStore();
      final updates = (await PoseHubCatalogUpdates.start(
        store: store,
        http: http,
        assetRootDirectory: root.path,
        loadLocal: () async => baseline,
      ))!;
      final policy = await HipPublicMedia.load(
        activeCatalog: baseline,
        rootDirectory: root.path,
      );
      return (root: root, assets: store, updates: updates, policy: policy);
    }))!;
    final store = HipStore(content: loadContent(), storage: MemoryStorage());

    try {
      await tester.pumpWidget(
        HipApp(
          store: store,
          mediaPolicy: situation.policy,
          catalogUpdates: situation.updates,
          videoEnabled: false,
        ),
      );
      for (var i = 0; i < 80 && !downloadStarted.isCompleted; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(downloadStarted.isCompleted, isTrue);
      await _pumpCatalogUntil(
        tester,
        () => find
            .byType(trainer.PoseHubCatalogUpdateDialog)
            .evaluate()
            .isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(trainer.PoseHubCatalogUpdateDialog), findsOneWidget);
      expect(find.text(nextPack), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      interruptDownload.complete();
      final failed = await tester.runAsync(
        situation.updates.controller.checkNow,
      );
      expect(failed, trainer.PoseHubCatalogUpdateOutcome.failed);
      await tester.pumpAndSettle();
      expect(find.text('动作库更新未生效，仍可使用当前目录。'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(
        await trainer.readVerifiedPoseHubCatalog(situation.assets),
        isNull,
      );
      expect(
        trainer.poseHubPackVersionOf(situation.policy.catalog),
        hipBundledPoseHubPack,
      );

      hasNewerVersion = false;
      await tester.tap(find.text('重试'));
      await tester.runAsync(situation.updates.controller.checkNow);
      await tester.pumpAndSettle();
      expect(find.byType(trainer.PoseHubCatalogUpdateDialog), findsNothing);
      expect(find.byKey(const ValueKey('home-more')), findsOneWidget);
    } finally {
      if (!interruptDownload.isCompleted) interruptDownload.complete();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(situation.updates.dispose);
      situation.policy.repository.dispose();
      HipPublicMedia.current = null;
      PoseHubCatalogUpdates.activeStore = null;
      trainer.PoseHubActionLibrary.useVerifiedCache(null);
      store.dispose();
      await tester.runAsync(() => situation.root.delete(recursive: true));
    }
  });

  testWidgets('a retried download activates the library before confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});

    final fixture = (await tester.runAsync(_NewCatalogFixture.load))!;
    final root = (await tester.runAsync(
      () => Directory('.dart_tool').createTemp('posehub-activation-'),
    ))!;
    final oldPolicy = HipPublicMedia.current;
    final oldLibrary = HipSharedLibrary.current;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => root.path);

    final updates = <PoseHubCatalogUpdates>[];
    final checks = <trainer.PoseHubCatalogUpdateOutcome>[];
    Future<PoseHubCatalogUpdates> openUpdates() async {
      final update = (await PoseHubCatalogUpdates.start(
        store: trainer.createPoseHubCatalogFileStore('${root.path}/catalog'),
        http: fixture.http,
        assetRootDirectory: root.path,
        loadLocal: () async => fixture.previous,
        onOutcome: checks.add,
      ))!;
      updates.add(update);
      return update;
    }

    final summary = find.text('已更新到 r2-v47，共 2 个动作');
    final action = find.byKey(
      const ValueKey('drill-card-${_NewCatalogFixture.id}'),
    );
    final search = find.byKey(const ValueKey('lib-search'));

    try {
      final first = (await tester.runAsync(openUpdates))!;
      await tester.pumpWidget(
        HipApp(catalogUpdates: first, videoEnabled: false),
      );
      await _pumpCatalogUntil(tester, () => fixture.started.isCompleted);
      await _pumpCatalogUntil(
        tester,
        () => find
            .byType(trainer.PoseHubCatalogUpdateDialog)
            .evaluate()
            .isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('更新动作库'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        trainer.poseHubPackVersionOf(HipPublicMedia.current!.catalog),
        hipBundledPoseHubPack,
      );
      expect(
        HipSharedLibrary.current!.allowedActionIds,
        isNot(contains(_NewCatalogFixture.id)),
      );
      expect(summary, findsNothing);

      fixture.firstDownload.complete();
      await _pumpCatalogUntil(
        tester,
        () => find.text('重试').evaluate().isNotEmpty,
      );
      await _pumpCatalogUntil(tester, () => checks.isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('动作库更新未生效，仍可使用当前目录。'), findsOneWidget);
      expect(checks, [trainer.PoseHubCatalogUpdateOutcome.failed]);
      expect(summary, findsNothing);

      await tester.tap(find.text('重试'));
      await _pumpCatalogUntil(tester, () => summary.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        trainer.poseHubPackVersionOf(HipPublicMedia.current!.catalog),
        'r2-v47',
      );
      expect(
        HipSharedLibrary.current!.allowedActionIds,
        contains(_NewCatalogFixture.id),
      );
      expect(
        fixture.http.requests.where((uri) => uri == fixture.catalogUri),
        hasLength(2),
      );

      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byType(trainer.PoseHubCatalogUpdateDialog), findsNothing);
      await openPractice(tester);
      await tester.enterText(search, _NewCatalogFixture.name);
      await tester.pumpAndSettle();
      expect(action, findsOneWidget);
      expect(find.text('1 个动作'), findsOneWidget);

      final part = tester.widget<ActionCard>(action).item.parts.first;
      await tester.tap(find.byKey(const ValueKey('action-filter')));
      await tester.pumpAndSettle();
      final facet = find.byKey(ValueKey('filter-part-$part'));
      await tester.ensureVisible(facet);
      await tester.tap(facet);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('filter-apply')));
      await tester.pumpAndSettle();
      expect(action, findsOneWidget);

      await tester.tap(action);
      await _pumpCatalogUntil(
        tester,
        () => find.byType(trainer.TrainingLibraryDetail).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(trainer.TrainingLibraryDetail),
          matching: find.text(_NewCatalogFixture.name),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(first.dispose);
      updates.remove(first);
      fixture.http.requests.clear();
      checks.clear();

      final reopened = (await tester.runAsync(openUpdates))!;
      await tester.pumpWidget(
        HipApp(catalogUpdates: reopened, videoEnabled: false),
      );
      await _pumpCatalogUntil(tester, () => checks.isNotEmpty);
      await tester.pumpAndSettle();
      expect(checks, [trainer.PoseHubCatalogUpdateOutcome.notModified]);
      expect(fixture.http.requests, [fixture.http.pointer]);
      expect(find.byType(trainer.PoseHubCatalogUpdateDialog), findsNothing);
      expect(summary, findsNothing);
      await openPractice(tester);
      await tester.enterText(search, _NewCatalogFixture.name);
      await tester.pumpAndSettle();
      expect(action, findsOneWidget);
    } finally {
      if (!fixture.firstDownload.isCompleted) fixture.firstDownload.complete();
      await tester.pumpWidget(const SizedBox.shrink());
      for (final update in updates) {
        await tester.runAsync(update.dispose);
      }
      messenger.setMockMethodCallHandler(pathProvider, null);
      HipPublicMedia.current = oldPolicy;
      HipSharedLibrary.current = oldLibrary;
      PoseHubCatalogUpdates.activeStore = null;
      trainer.PoseHubActionLibrary.useVerifiedCache(null);
      await tester.runAsync(() => root.delete(recursive: true));
    }
  });
}

Future<void> _pumpCatalogUntil(
  WidgetTester tester,
  bool Function() ready,
) async {
  // The real filesystem and image decoders cannot advance on the fake clock.
  for (var i = 0; i < 240 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(ready(), isTrue);
}

final class _NewCatalogFixture {
  const _NewCatalogFixture({
    required this.previous,
    required this.catalogUri,
    required this.http,
    required this.started,
    required this.firstDownload,
  });

  static const id = 'h-hiplab-catalog-update-fixture';
  static const name = '测试腕部动作';
  static const _sourceId = 's-pigeon';

  final coach.PoseHubAppTestCatalog previous;
  final Uri catalogUri;
  final _CatalogFixtureHttp http;
  final Completer<void> started;
  final Completer<void> firstDownload;

  static Future<_NewCatalogFixture> load() async {
    final baselineBytes = await File(hipPublicCatalogAsset).readAsBytes();
    final semanticBytes = await File(hipPublicSemanticsAsset).readAsBytes();
    final bundled = coach.PoseHubAppTestCatalog.fromBytes(
      baselineBytes,
      semanticCatalogBytes: semanticBytes,
    );
    final source = bundled.tryGet(_sourceId)!;
    final canonical =
        jsonDecode(utf8.decode(semanticBytes)) as Map<String, Object?>;
    final drills = (canonical['drills']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final definition = drills.singleWhere((row) => row['id'] == _sourceId);
    final newSemantic = utf8.encode(
      jsonEncode({
        ...canonical,
        'drills': [
          ...drills,
          {
            ...definition,
            'id': id,
            'name': {'zh': name, 'en': 'Fixture wrist move'},
          },
        ],
      }),
    );
    // Reuse bundled fixture artwork bytes, but give the new action its own
    // delivery paths. The SDK rejects duplicate or mismatched media paths.
    final clone =
        jsonDecode(jsonEncode(source.raw).replaceAll(_sourceId, id))
            as Map<String, Object?>;
    final files = source.allMediaFiles.toList();
    final bytes = files.fold(0, (sum, file) => sum + file.bytes);
    Map<String, Object?> record(String pack, {required bool extra}) => {
      ...bundled.raw,
      'pack': pack,
      'actions': [
        source.raw,
        if (extra) {...clone, 'nameZh': name},
      ],
      'totalCount': extra ? 2 : 1,
      'readyCount': extra ? 2 : 1,
      'pendingCount': 0,
      'trainingSemantics': {
        ...bundled.raw['trainingSemantics'] as Map<String, Object?>,
        'definitionCompleteCount': extra ? 2 : 1,
        'definitionCompleteIds': [_sourceId, if (extra) id],
        'incompleteActionIds': const <String>[],
      },
      'semanticCatalog': {
        ...bundled.raw['semanticCatalog'] as Map<String, Object?>,
        if (extra) 'bytes': newSemantic.length,
        if (extra) 'sha256': coach.sha256Hex(newSemantic),
      },
      'mediaDistribution': {
        ...bundled.raw['mediaDistribution'] as Map<String, Object?>,
        'mediaFiles': files.length * (extra ? 2 : 1),
        'mediaBytes': bytes * (extra ? 2 : 1),
      },
    };
    final previous = coach.PoseHubAppTestCatalog.fromBytes(
      utf8.encode(jsonEncode(record(hipBundledPoseHubPack, extra: false))),
      semanticCatalogBytes: semanticBytes,
    );
    final catalogBytes = utf8.encode(jsonEncode(record('r2-v47', extra: true)));
    final candidate = coach.PoseHubAppTestCatalog.fromBytes(
      catalogBytes,
      semanticCatalogBytes: newSemantic,
    );
    final base = trainer.PoseHubActionLibrary.mediaBaseUriFor(candidate);
    final pointer = PoseHubCatalogUpdates.buildConfig.pointerUri;
    final catalog = pointer.resolve('../r2-v47/catalog.json');
    final started = Completer<void>();
    final firstDownload = Completer<void>();
    final http = _CatalogFixtureHttp(pointer, {
      pointer: () async => utf8.encode(
        jsonEncode({
          'schema': 1,
          'pack': 'r2-v47',
          'catalog': catalog.toString(),
          'catalog_bytes': catalogBytes.length,
          'catalog_sha256': coach.sha256Hex(catalogBytes),
          'min_sdk': '0.8.0',
          'published_at': '2026-12-03T19:00:00+08:00',
        }),
      ),
      catalog: () async {
        if (!started.isCompleted) {
          started.complete();
          await firstDownload.future;
          throw const SocketException('fixture transfer interrupted');
        }
        return catalogBytes;
      },
      catalog.resolve(candidate.semanticCatalogFile.path): () async =>
          newSemantic,
      for (final action in candidate.allActions) ...{
        action.cover.resolve(base): () =>
            File(HipPublicMedia.coverAssetFor(_sourceId)!).readAsBytes(),
        action.thumbnail.resolve(base): () =>
            File(HipPublicMedia.thumbnailAssetFor(_sourceId)!).readAsBytes(),
      },
    });
    return _NewCatalogFixture(
      previous: previous,
      catalogUri: catalog,
      http: http,
      started: started,
      firstDownload: firstDownload,
    );
  }
}

class _CatalogFixtureHttp implements trainer.PoseHubCatalogHttpClient {
  _CatalogFixtureHttp(this.pointer, this.files);
  final Uri pointer;
  final Map<Uri, Future<List<int>> Function()> files;
  final requests = <Uri>[];

  @override
  Future<trainer.PoseHubCatalogHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const {},
    int maxBytes = 64 * 1024 * 1024,
  }) async {
    requests.add(uri);
    if (uri == pointer && headers['If-None-Match'] == 'fixture-etag') {
      return trainer.PoseHubCatalogHttpResponse(304, Uint8List(0));
    }
    final read = files[uri];
    if (read == null) throw StateError('Unexpected fixture request $uri');
    final bytes = await read();
    if (bytes.length > maxBytes) {
      throw StateError('Fixture exceeds request cap');
    }
    return trainer.PoseHubCatalogHttpResponse(
      200,
      Uint8List.fromList(bytes),
      etag: uri == pointer ? 'fixture-etag' : null,
    );
  }
}
