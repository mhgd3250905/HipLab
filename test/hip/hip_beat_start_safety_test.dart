import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/trainer/hip_trainer_plan.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/engine.dart' as trainer;

const _plan = coach.TrainingPlan(
  id: 'pain-balancing',
  source: 'template',
  title: 'Pain balancing',
  goal: 'hip-mobility',
  scene: 'home',
  level: 1,
  targetMinutes: 3,
  blocks: [
    coach.PlanBlock(
      id: 'main',
      name: 'Main',
      type: coach.BlockType.main,
      rounds: 2,
      items: [
        coach.PlanItem(
          exerciseId: 'counted',
          mode: coach.DoseMode.reps,
          reps: 5,
          sets: 2,
          perSide: true,
          restSeconds: 15,
          segments: [
            coach.PlanSegment(
              id: 'hold-segment',
              exerciseId: 'counted',
              mode: coach.DoseMode.reps,
              reps: 5,
              holdSeconds: 2,
            ),
          ],
        ),
        coach.PlanItem(
          exerciseId: 'timed',
          mode: coach.DoseMode.time,
          workSeconds: 23,
          sets: 1,
          perSide: false,
          restSeconds: 15,
        ),
        coach.PlanItem(
          exerciseId: 'manual',
          mode: coach.DoseMode.reps,
          reps: 5,
          sets: 1,
          perSide: false,
          restSeconds: 15,
        ),
      ],
    ),
  ],
);

final _builder = trainer.SessionBuilder(
  rhythms: const {
    'counted': trainer.Rhythm(
      kind: trainer.ActionKind.repHold,
      lead: 1,
      phases: [
        trainer.KitPhase('go', 1, []),
        trainer.KitPhase('hold', 1, []),
        trainer.KitPhase('back', 1, []),
      ],
    ),
    'timed': trainer.Rhythm.timedHold,
    'manual': trainer.Rhythm.selfPacedReps,
  },
);

void main() {
  test('shortening beat-start work keeps its cadence and complete reps', () {
    final phases = _builder.phases(_plan);
    final shortened = sdkSafetyPhases(_builder, _plan, workScale: {0: .5});
    expect(shortened, hasLength(phases.length));
    for (final (index, original) in phases.indexed) {
      final phase = shortened[index];
      expect(phase.kind, original.kind);
      expect(phase.itemIndex, original.itemIndex);
      expect(phase.blockIndex, original.blockIndex);
      expect(phase.itemInBlock, original.itemInBlock);
      expect(phase.round, original.round);
      expect(phase.set, original.set);
      expect(phase.side, original.side);
      expect(phase.segment, same(original.segment));
      expect(phase.item, same(original.item));
      expect(phase.repCountTiming, original.repCountTiming);
      expect(phase.holdSeconds, original.holdSeconds);
      if (original.isWork && original.itemIndex == 0) {
        expect(original.reps, 5);
        expect(original.repBeatSeconds, 4);
        expect(phase.reps, 2);
        expect(phase.seconds, 8);
        expect(phase.repBeatSeconds, 4);
        expect(phase.repAt(0), 1);
        expect(phase.repAt(3.9), 1);
        expect(phase.repAt(4), 2);
      } else {
        expect(phase.seconds, original.seconds);
        expect(phase.reps, original.reps);
      }
    }
  });

  test('a budget must fit a full beat or omit the whole occurrence', () {
    final work = _builder.phases(_plan).firstWhere((phase) => phase.isWork);
    expect(sdkCanFitFullRep(work, .2), isTrue);
    expect(sdkCanFitFullRep(work, .1), isFalse);
    final shortened = sdkSafetyPhases(_builder, _plan, workScale: {0: .1});
    expect(shortened.any((phase) => phase.itemIndex == 0), isFalse);
    expect(
      shortened.any((phase) => phase.isWork && phase.itemIndex == 3),
      isTrue,
    );
    expect(shortened.last.kind, trainer.PhaseKind.done);
  });

  test('timed and manual work keep their previous shortening behavior', () {
    final original = _builder.phases(_plan);
    final shortened = sdkSafetyPhases(
      _builder,
      _plan,
      workScale: {1: .5, 2: .5},
    );
    for (final (index, before) in original.indexed) {
      final phase = shortened[index];
      final scaled =
          before.isWork && (before.itemIndex == 1 || before.itemIndex == 2);
      expect(
        phase.seconds,
        scaled ? (before.seconds * .5).ceil() : before.seconds,
      );
      expect(phase.selfPaced, before.selfPaced);
      expect(phase.startsRepsOnBeat, before.startsRepsOnBeat);
      expect(phase.reps, before.reps);
    }
  });
}
