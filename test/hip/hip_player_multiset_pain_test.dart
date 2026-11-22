// PR #22 F7: the pain-halving short-rep guard must use the sets the session
// script really plays on each side (PlanStep.sets + the tight side's extra
// set), not a fixed 1 / 2. Rule: if any side / set cannot fit one full rep,
// the current action is skipped.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/control/hip_store.dart';
import 'package:hiplab/hip/domain/hip_assessment.dart';
import 'package:hiplab/hip/domain/hip_library.dart';
import 'package:hiplab/hip/domain/hip_models.dart';
import 'package:hiplab/hip/domain/hip_session.dart';
import 'package:hiplab/hip/ui/hip_app.dart';
import 'package:hiplab/hip/ui/hip_player_page.dart';

import 'package:ugk_trainer_runtime/ugk_trainer.dart' as trainer;

import 'hip_domain_test.dart' show MemoryStorage, loadContent;
import 'trainer_test_pump.dart';
import 'public_media_fixture.dart';

int _secondsLeft(WidgetTester tester) => int.parse(
  tester
      .widget<trainer.TrainerV1PhaseCountdown>(
        find.byType(trainer.TrainerV1PhaseCountdown),
      )
      .value,
);

Future<HipStore> _store() async {
  final store = HipStore(
    content: loadContent(),
    storage: MemoryStorage(),
    clock: () => DateTime(2026, 10, 19, 10),
  );
  await store.initialize();
  store
    ..safety = {'pregnancy': false, 'surgery': false, 'acute': false}
    ..identity = HipIdentity.office
    ..scene = HipScene.chair
    ..minutes = 5;
  return store;
}

Future<void> _open(
  WidgetTester tester,
  HipStore store,
  TrainingPlan plan,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    HipApp(
      mediaPolicy: installPublicMediaFixture().policy,
      store: store,
      videoEnabled: false,
    ),
  );
  await tester.pumpAndSettle();
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push<void>(
        MaterialPageRoute(
          builder: (_) => HipPlayerPage(store: store, plan: plan),
        ),
      );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('skip'))); // prep -> work
  await tester.pumpAndSettle();
  expect(find.text(plan.steps.first.drill.name), findsOneWidget);
}

Future<void> _pinch(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('discomfort')));
  await pumpPainSheet(tester);
  await tester.tap(find.byKey(const ValueKey('pain-pinch')));
  await tester.pumpAndSettle();
}

Future<void> _dispose(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// A skip still offers feedback during the rest before [next].
Future<void> _restThenNext(
  WidgetTester tester,
  TrainingPlan plan,
  String next,
) async {
  expect(find.text('即将开始 · $next'), findsOneWidget);
  expect(
    find.text('1/${plan.steps.length}', findRichText: true),
    findsOneWidget,
  );
  expect(find.byKey(const ValueKey('discomfort')), findsNothing);
  final feedback = find.byKey(const ValueKey('player-v1-rest-comfortable'));
  await pumpTrainerControl(tester, feedback);
  for (final choice in ['comfortable', 'tight', 'pain']) {
    expect(find.byKey(ValueKey('player-v1-rest-$choice')), findsOneWidget);
  }
  final before = _secondsLeft(tester);
  expect(
    before,
    inInclusiveRange(plan.transitionSeconds - 2, plan.transitionSeconds),
  );
  await tester.pump(const Duration(seconds: 2));
  expect(_secondsLeft(tester), inInclusiveRange(before - 3, before - 1));
  for (final choice in ['comfortable', 'tight', 'pain']) {
    expect(find.byKey(ValueKey('player-v1-rest-$choice')), findsOneWidget);
  }
  expect(feedback.hitTestable(), findsOneWidget);
  await tester.pump(Duration(seconds: _secondsLeft(tester) + 1));
  await tester.pump(
    trainer.TrainerMotion.calm + const Duration(milliseconds: 20),
  );
  expect(feedback, findsNothing);
  expect(find.byKey(const ValueKey('discomfort')), findsOneWidget);
  expect(find.text(next), findsOneWidget);
  expect(
    find.text('2/${plan.steps.length}', findRichText: true),
    findsOneWidget,
  );
}

TrainingPlan _group(
  HipStore store,
  List<(String, LibraryDose)> steps, {
  TrainingProfile profile = const TrainingProfile(),
}) {
  final c = store.content;
  return store.planner.customPlan(
    CustomRoutine(
      id: 'f7',
      name: 'F7',
      steps: [
        for (final (id, dose) in steps) CustomStep.fromDose(c.kit(id)!, dose),
      ],
    ),
    profile,
  )!;
}

void main() {
  group('F7 pain halving uses the real sets per side', () {
    for (final sets in [2, 3]) {
      testWidgets('F7 单练 h-squat 1 次 × $sets 组 (unsided): 疼 → 关节夹着疼 '
          'skips the action and reaches the end page', (tester) async {
        final store = await _store();
        final plan = store.planner.singlePlan(
          store.content.drill('h-squat'),
          LibraryDose(reps: 1, sets: sets),
          const TrainingProfile(),
        )!;
        expect(plan.steps.single.sets, sets);
        await _open(tester, store, plan);
        await _pinch(tester);
        // The completion transition keeps the final clock mounted at zero
        // behind the result page. No further work should run.
        expect(
          tester
              .widget<trainer.TrainerV1PhaseCountdown>(
                find.byType(trainer.TrainerV1PhaseCountdown),
              )
              .value,
          '0',
        );
        expect(find.byKey(const ValueKey('pause')).hitTestable(), findsNothing);
        expect(find.byKey(const ValueKey('player-done-note')), findsOneWidget);
        expect(find.text('练完了，干得漂亮'), findsOneWidget);
        expect(store.sessions.single.completed, isFalse);
        expect(store.sessions.single.trainerResult!['full'], isFalse);
        expect(find.byKey(const ValueKey('player-again')), findsOneWidget);
        await _dispose(tester);
      });
    }

    testWidgets('F7 group h-squat 1 次 × 3 组 → skip, rest, then the '
        'next step runs', (tester) async {
      final store = await _store();
      final plan = _group(store, [
        ('h-squat', const LibraryDose(reps: 1, sets: 3)),
        ('s-figure4', const LibraryDose(seconds: 30)),
      ]);
      await _open(tester, store, plan);
      await _pinch(tester);
      await _restThenNext(tester, plan, plan.steps[1].drill.name);
      await _dispose(tester);
    });

    testWidgets('F7 sided glute-max-A 1 次 × 2 组 (no tight side) → skip, rest, '
        'then the next step runs', (tester) async {
      final store = await _store();
      final plan = _group(store, [
        ('glute-max-A', const LibraryDose(reps: 1, sets: 2)),
        ('s-figure4', const LibraryDose(seconds: 30)),
      ]);
      expect(plan.steps.first.extraSide, isNull);
      expect(plan.steps.first.sided, isTrue);
      await _open(tester, store, plan);
      expect(
        find.textContaining(RegExp(r'(^| · )(右侧|左侧)( · |$)')),
        findsOneWidget,
      );
      await _pinch(tester);
      await _restThenNext(tester, plan, plan.steps[1].drill.name);
      await _dispose(tester);
    });

    testWidgets('F7 sided glute-max-A 1 次 × 3 组, left tight (+1 组) → skip, '
        'rest, then the next step runs', (tester) async {
      final store = await _store();
      final dir = store.content.drill('glute-max-A').directions.first;
      final plan = _group(store, [
        ('glute-max-A', const LibraryDose(reps: 1, sets: 3)),
        ('s-figure4', const LibraryDose(seconds: 30)),
      ], profile: TrainingProfile(asymmetry: {dir: HipSide.left}));
      expect(plan.steps.first.extraSide, HipSide.left);
      await _open(tester, store, plan);
      await _pinch(tester);
      await _restThenNext(tester, plan, plan.steps[1].drill.name);
      await _dispose(tester);
    });

    testWidgets('F7 control: h-squat 4 次 × 2 组 still fits one rep per set '
        'after halving → keeps going at half range, not skipped', (
      tester,
    ) async {
      final store = await _store();
      final plan = store.planner.singlePlan(
        store.content.drill('h-squat'),
        const LibraryDose(reps: 4, sets: 2),
        const TrainingProfile(),
      )!;
      await _open(tester, store, plan);
      List<trainer.SessionPhase> workPhases() {
        final player = tester.widget<trainer.TrainerPlayer>(
          find.byType(trainer.TrainerPlayer),
        );
        return player.sessionBuilder!
            .phases(player.plan)
            .where((p) => p.isWork && p.itemIndex == 0)
            .toList();
      }

      final full = workPhases();
      expect(full, hasLength(2), reason: 'the two authored sets both run');
      final fullSeconds = full.fold<double>(0, (sum, p) => sum + p.seconds);
      expect(fullSeconds, plan.steps.single.seconds);
      await _pinch(tester);
      expect(find.byKey(const ValueKey('player-done-note')), findsNothing);
      expect(find.text(plan.steps.single.drill.name), findsOneWidget);
      final reduced = workPhases();
      expect(reduced, hasLength(full.length));
      for (var i = 0; i < reduced.length; i++) {
        expect(reduced[i].seconds, closeTo(full[i].seconds / 2, .001));
        expect(reduced[i].seconds, greaterThan(0));
        expect(
          reduced[i].reps,
          greaterThanOrEqualTo(1),
          reason: 'each shortened set must still fit a complete rep',
        );
      }
      // Counted work displays a rep number; it is not a seconds countdown.
      expect(
        tester
            .widget<trainer.TrainerV1PhaseCountdown>(
              find.byType(trainer.TrainerV1PhaseCountdown),
            )
            .value,
        '1',
      );
      // Check the running engine consumes those reduced phases too, rather
      // than merely exposing changed builder data while playing the old dose.
      final reducedSeconds = reduced.fold<double>(
        0,
        (sum, p) => sum + p.seconds,
      );
      expect(reducedSeconds, closeTo(fullSeconds / 2, .001));
      for (var i = 0; i < reducedSeconds.ceil() + 10; i++) {
        if (find.byKey(const ValueKey('finish')).evaluate().isNotEmpty) break;
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('finish')), findsOneWidget);
      expect(store.sessions.single.completed, isTrue);
      await _dispose(tester);
    });
  });
}
