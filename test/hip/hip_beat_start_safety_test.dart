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

  test('shortened segmented sets announce and display the adjusted total', () {
    final originalBlock = _plan.blocks.single;
    final plan = _plan.copyWith(
      blocks: [
        coach.PlanBlock(
          id: originalBlock.id,
          name: originalBlock.name,
          type: originalBlock.type,
          rounds: originalBlock.rounds,
          items: [
            originalBlock.items.first.copyWith(
              perSide: false,
              segments: [
                originalBlock.items.first.segments.single,
                const coach.PlanSegment(
                  id: 'second-hold',
                  exerciseId: 'counted',
                  mode: coach.DoseMode.reps,
                  reps: 3,
                  holdSeconds: 2,
                ),
              ],
            ),
            ...originalBlock.items.skip(1),
          ],
        ),
      ],
    );

    final original = _builder.phases(plan);
    final reduced = sdkSafetyPhases(_builder, plan, workScale: {0: .5});
    for (final set in [1, 2]) {
      final work = reduced.where(
        (p) => p.isWork && p.itemIndex == 0 && p.set == set,
      );
      expect(work.map((p) => p.reps), [2, 1]);
      expect(work.map((p) => p.seconds), [8.0, 4.0]);
      expect(work.map((p) => p.repCountOffset), [0, 2]);
      expect(work.map((p) => p.countedSetReps), [3, 3]);
      expect(work.map((p) => p.endsCountedSet), [false, true]);
      expect(work.map((p) => p.precedesFinalCountedRep), [true, false]);
    }
    for (final (index, phase) in original.indexed) {
      if (!phase.isWork || phase.itemIndex != 0) {
        expect(reduced[index].seconds, phase.seconds);
        expect(reduced[index].kind, phase.kind);
        expect(reduced[index].countedSetReps, phase.countedSetReps);
      }
    }
  });

  test('pain shortening preserves guided setup, set exits and side order', () {
    final guide = coach.PoseHubVoiceGuide.tryParse({
      'format': coach.PoseHubVoiceGuide.format,
      'status': 'ready',
      'mode': 'reps',
      'phaseCues': 'first-2-reps',
      'repSeconds': 4,
      'count': {'key': 'n.{rep}', 'at': 'rep-start'},
      'sides': {
        'order': ['right', 'left'],
        'perSide': 'each-side-separately',
      },
    });
    expect(guide, isNotNull);
    final builder = trainer.SessionBuilder(
      rhythms: {'counted': _builder.rhythms['counted']!.withHold(2)},
      voiceGuideFor: (_) => guide,
      guideSideSwitchSecondsFor: (_) => 9,
    );
    final block = _plan.blocks.single;
    final plan = _plan.copyWith(
      blocks: [
        coach.PlanBlock(
          id: block.id,
          name: block.name,
          type: block.type,
          items: [block.items.first.copyWith(segments: const [])],
        ),
      ],
    );
    final original = builder.phases(plan);
    final reduced = sdkSafetyPhases(builder, plan, workScale: {0: .5});
    final work = reduced.where((p) => p.isWork);
    expect(work.map((p) => p.side), [
      trainer.Side.right,
      trainer.Side.right,
      trainer.Side.left,
      trainer.Side.left,
    ]);
    expect(work.map((p) => p.set), [1, 2, 1, 2]);
    expect(work.map((p) => p.reps), [2, 2, 2, 2]);
    expect(work.map((p) => p.seconds), [8.0, 8.0, 8.0, 8.0]);
    expect(work.map((p) => p.voiceGuideSetExit), [
      trainer.VoiceGuideSetExit.moreSetsSameSide,
      trainer.VoiceGuideSetExit.sideDone,
      trainer.VoiceGuideSetExit.moreSetsSameSide,
      trainer.VoiceGuideSetExit.allDone,
    ]);
    for (final (index, phase) in original.indexed) {
      if (!phase.isWork) {
        expect(reduced[index].kind, phase.kind);
        expect(reduced[index].seconds, phase.seconds);
        expect(reduced[index].afterGuidedSet, phase.afterGuidedSet);
      }
    }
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
