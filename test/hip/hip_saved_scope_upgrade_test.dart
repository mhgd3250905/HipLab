import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/control/hip_store.dart';
import 'package:hiplab/hip/data/hip_action_scope.dart';
import 'package:hiplab/hip/data/hip_content_loader.dart';
import 'package:hiplab/hip/data/hip_public_catalog.dart';
import 'package:hiplab/hip/data/hip_shared_library.dart';
import 'package:hiplab/hip/domain/hip_library.dart';
import 'package:hiplab/hip/domain/hip_models.dart';
import 'package:hiplab/hip/ui/library/group_editor_page.dart';
import 'package:hiplab/hip/ui/library/library_actions.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;

import 'hip_domain_test.dart' show loadContent, MemoryStorage;

const _previous = 'h-b-stance-bridge';
const _other = 'h-band-bent-over-row';

coach.PoseHubAppTestCatalog _delivery({
  String? retire,
  String? disableTraining,
}) {
  final catalogBytes = File(hipPublicCatalogAsset).readAsBytesSync();
  final raw = jsonDecode(utf8.decode(catalogBytes)) as Map<String, Object?>;
  final target = retire ?? disableTraining;
  if (target != null) {
    final actions = raw['actions']! as List;
    final action = actions.cast<Map<String, Object?>>().singleWhere(
      (action) => action['id'] == target,
    );
    if (retire != null) {
      action['status'] = 'retired';
    } else {
      action['availableForTraining'] = false;
    }
    raw['pack'] = 'r2-v47';
  }
  return coach.PoseHubAppTestCatalog.fromBytes(
    target == null ? catalogBytes : utf8.encode(jsonEncode(raw)),
    semanticCatalogBytes: File(hipPublicSemanticsAsset).readAsBytesSync(),
  );
}

Future<HipStore> _restore(HipContent content, List<CustomStep> steps) async {
  final storage = MemoryStorage();
  final authored = CustomRoutine(
    id: 'saved-on-v44',
    name: 'My group',
    steps: steps,
    restSeconds: 20,
  );
  await storage.write(
    HipStore.storageKey,
    jsonEncode({
      'customRoutines': CustomRoutinesCodec.encode([authored]),
    }),
  );
  final store = HipStore(content: content, storage: storage);
  addTearDown(store.dispose);
  await store.initialize();
  return store;
}

void main() {
  test(
    'r2-v46 preserves saved doses for a previously downloaded action',
    () async {
      final delivery = _delivery();
      final content = applyHipPublicTraining(loadContent(), delivery);
      expect(content.priorStableActionIds, hasLength(248));
      const steps = [CustomStep(_previous, reps: 7, sets: 2)];
      final store = await _restore(content, steps);

      final restored = store.customRoutines.single;
      expect(restored.removed, 0);
      expect(restored.steps, steps);
      final plan = store.planner.customPlan(restored, store.profile)!;
      expect(plan.steps.single.drill.id, _previous);
      expect(plan.sdkPlan!.items.single.reps, 7);
      expect(plan.sdkPlan!.items.single.sets, 2);
      expect(plan.transitionSeconds, 20);
      expect(inSdkLibrary(store.content, _other), isFalse);
      expect(canJoinGroup(store.content, _previous), isFalse);
      expect(
        hipSharedLibraryForCatalog(store.content, delivery).allowedActionIds,
        hiplabBundledLibraryActionIds,
      );

      // Re-saving after a catalogue refresh must keep the same authored dose.
      store.usePublicTrainingContent(content);
      final edited = await store.saveCustomRoutine(restored);
      expect(edited.steps, steps);
      expect(
        store.planner.customPlan(edited, store.profile)!.steps.single.drill.id,
        _previous,
      );
      expect(inSdkLibrary(store.content, _previous), isFalse);
      expect(
        inSdkLibrary(store.content, _previous, includeSaved: true),
        isTrue,
      );
    },
  );

  test(
    'prior stable compatibility keeps unavailable actions out of saved groups',
    () async {
      final bundled = _delivery();
      final active = _delivery(disableTraining: _other);
      final content = applyHipPublicTraining(
        loadContent(),
        active,
        bundledCatalog: bundled,
      );
      const allowed = CustomStep(_previous, reps: 7, sets: 2);
      final store = await _restore(content, const [
        allowed,
        CustomStep(_other),
        CustomStep('t-pushup-plus'),
        CustomStep('no-such-public-action'),
        CustomStep('n-thomas-test'),
      ]);
      final restored = store.customRoutines.single;
      expect(restored.steps, [allowed]);
      expect(restored.removed, 4);
      expect(hipPublicLibraryIds(store.content), hiplabBundledLibraryActionIds);
      expect(active.tryGet(_other)!.availableForTraining, isFalse);
    },
  );

  test(
    'retired but still trainable moves survive only in saved groups',
    () async {
      final active = _delivery(retire: _previous);
      final content = applyHipPublicTraining(
        loadContent(),
        active,
        bundledCatalog: _delivery(),
      );
      const steps = [CustomStep(_previous, reps: 7, sets: 2)];
      final store = await _restore(content, steps);
      final restored = store.customRoutines.single;
      expect(active.tryGet(_previous)!.browsable, isFalse);
      expect(active.tryGet(_previous)!.availableForTraining, isTrue);
      expect(restored.steps, steps);
      expect(canJoinGroup(store.content, _previous), isFalse);
      expect(
        hipSharedLibraryForCatalog(store.content, active).allowedActionIds,
        isNot(contains(_previous)),
      );
      final item = store.planner
          .customPlan(restored, store.profile)!
          .sdkPlan!
          .items
          .single;
      expect(item.reps, 7);
      expect(item.sets, 2);
    },
  );

  testWidgets('training removal during dose editing leaves the row removable', (
    tester,
  ) async {
    const id = 'h-boat-pose';
    final bundled = _delivery();
    final content = applyHipPublicTraining(loadContent(), bundled);
    final store = await _restore(content, const [
      CustomStep(id),
      CustomStep(_previous),
    ]);
    final actions = LibraryActions(
      store: store,
      startPlan: (_, {from, radius = 0, originColor}) async {},
    );
    Widget editor() => MaterialApp(
      home: GroupEditorPage(
        actions: actions,
        initial: store.customRoutines.single,
      ),
    );
    await tester.pumpWidget(editor());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('editor-row-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dose-done')), findsOneWidget);
    store.usePublicTrainingContent(
      applyHipPublicTraining(
        loadContent(),
        _delivery(disableTraining: id),
        bundledCatalog: bundled,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('dose-value-up')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('dose-done')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(store.customRoutines.single.steps.first, const CustomStep(id));
    expect(
      store.planner
          .customPlan(store.customRoutines.single, store.profile)!
          .steps
          .single
          .drill
          .id,
      _previous,
    );
    final unavailable = find.byKey(const ValueKey('editor-unavailable-0'));
    expect(unavailable, findsOneWidget);
    await tester.drag(unavailable, const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(unavailable, findsNothing);
    expect(find.byKey(const ValueKey('editor-row-0')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
