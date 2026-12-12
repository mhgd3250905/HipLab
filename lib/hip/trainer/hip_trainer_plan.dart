import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/engine.dart' as trainer;

import '../domain/hip_session.dart';

export 'hip_sdk_session_builder.dart';

/// App plan identity and authored doses remain in HipLab. The trainer owns
/// execution; HipSessionBuilder supplies HipLab's per-side D-01 arrangement.
coach.TrainingPlan toTrainerPlan(TrainingPlan plan) =>
    plan.sdkPlan ??
    coach.TrainingPlan(
      id: 'hiplab-${plan.source.id}-${plan.refId ?? plan.title}',
      source: 'template',
      title: plan.title,
      goal: 'hip-mobility',
      scene: 'home',
      level: 1,
      targetMinutes: plan.minutes,
      blocks: [
        coach.PlanBlock(
          id: 'hiplab',
          name: plan.title,
          type: coach.BlockType.main,
          items: [
            for (final step in plan.steps)
              coach.PlanItem(
                exerciseId: step.drill.id,
                mode: coach.DoseMode.time,
                sets: step.sets,
                workSeconds: step.sided
                    ? (step.seconds - step.extraSeconds) ~/ 2
                    : step.seconds,
                perSide: step.sided,
                restSeconds: plan.transitionSeconds,
                note: step.dose,
                replacedFrom: step.replaced,
              ),
          ],
        ),
      ],
    );

/// App safety substitution changes only the named action. All plan structure,
/// occurrence identities, doses and rests continue through the SDK builder.
coach.TrainingPlan substituteSdkExercise(
  coach.TrainingPlan plan,
  String from,
  String to,
) {
  final json = plan.toJson();
  for (final block in json['blocks'] as List) {
    for (final item in block['items'] as List) {
      if (item['exerciseId'] == from) {
        item['exerciseId'] = to;
        item['replacedFrom'] = from;
      }
      for (final segment in item['segments'] as List? ?? const []) {
        if (segment['exerciseId'] == from) {
          segment['exerciseId'] = to;
          // A catalog replacement owns its rhythm, as in SDK TrainerPlayer.
          segment.remove('rhythm');
        }
      }
    }
  }
  return const coach.PlanCodec().decodeStrict(json).plan!;
}

/// The existing pain policy may shorten an occurrence or omit it. The SDK
/// phases retain their sets, rounds, segments and actual rest durations.
List<trainer.SessionPhase> sdkSafetyPhases(
  trainer.SessionBuilder builder,
  coach.TrainingPlan plan, {
  Map<int, double> workScale = const {},
  Set<int> omitted = const {},
}) {
  final phases = builder.phases(plan);
  final skipped = {...omitted};
  for (final phase in phases) {
    final scale = workScale[phase.itemIndex];
    if (scale != null &&
        phase.startsRepsOnBeat &&
        !sdkCanFitFullRep(phase, scale)) {
      skipped.add(phase.itemIndex);
    }
  }
  // Recompute the displayed set size and spoken count after a pain dose
  // changes the number of reps in any of its contiguous segments.
  return trainer.SessionBuilder.reconcileCountedSets([
    for (final phase in phases)
      if (phase.kind == trainer.PhaseKind.done ||
          !skipped.contains(phase.itemIndex))
        if (phase.isWork && workScale.containsKey(phase.itemIndex))
          _shortenSdkWork(phase, workScale[phase.itemIndex]!)
        else
          phase,
  ]);
}

trainer.SessionPhase _shortenSdkWork(trainer.SessionPhase phase, double scale) {
  final budget = (phase.seconds * scale).ceilToDouble();
  if (!phase.startsRepsOnBeat) return phase.withSeconds(budget);
  final reps = _wholeBeats(phase, budget);
  // withSeconds keeps the old rep count. Shorten by whole beats to keep pace.
  return trainer.SessionPhase(
    kind: phase.kind,
    seconds: reps * phase.repBeatSeconds,
    exerciseId: phase.exerciseId,
    item: phase.item,
    itemIndex: phase.itemIndex,
    blockIndex: phase.blockIndex,
    itemInBlock: phase.itemInBlock,
    set: phase.set,
    sets: phase.sets,
    round: phase.round,
    rounds: phase.rounds,
    side: phase.side,
    blockName: phase.blockName,
    reps: reps,
    repSeconds: phase.repSeconds,
    rhythm: phase.rhythm,
    selfPaced: phase.selfPaced,
    holdSeconds: phase.holdSeconds,
    nextExerciseId: phase.nextExerciseId,
    nextItem: phase.nextItem,
    doneExerciseId: phase.doneExerciseId,
    segmentId: phase.segmentId,
    segment: phase.segment,
    voiceGuideSetExit: phase.voiceGuideSetExit,
    afterGuidedSet: phase.afterGuidedSet,
    repCountTiming: phase.repCountTiming,
    repCountOffset: phase.repCountOffset,
    countedSetReps: phase.countedSetReps,
    endsCountedSet: phase.endsCountedSet,
    precedesFinalCountedRep: phase.precedesFinalCountedRep,
  );
}

int _wholeBeats(trainer.SessionPhase phase, double seconds) {
  final beat = phase.repBeatSeconds;
  if (beat <= 0) return 0;
  return ((seconds + trainer.SessionEngine.phaseEndTolerance) / beat)
      .floor()
      .clamp(0, phase.reps!);
}

bool sdkCanFitFullRep(trainer.SessionPhase phase, double scale) {
  final budget = (phase.seconds * scale).ceilToDouble();
  if (phase.startsRepsOnBeat) return _wholeBeats(phase, budget) > 0;
  if (!phase.isWork || phase.rhythm?.counted != true) return true;
  return phase.rhythm!
          .repPlan(reps: phase.reps, hold: phase.holdSeconds, seconds: budget)
          .reps >
      0;
}
