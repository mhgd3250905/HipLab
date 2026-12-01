import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/domain/hip_library.dart';
import 'package:hiplab/hip/domain/hip_models.dart';
import 'package:hiplab/hip/domain/hip_session.dart';
import 'package:hiplab/hip/trainer/hip_trainer_plan.dart';
import 'package:hiplab/hip/voice/session_script.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/engine.dart' as trainer;

import 'hip_domain_test.dart' show loadContent;
import 'hip_voice_test.dart' show loadVoiceLibrary;

List<String> _numbers(List<trainer.FiredCue> fired) => [
  for (final event in fired)
    for (final clip in event.cue.voiceClips)
      if (clip.startsWith('n.')) clip,
];

trainer.SessionRunner _localRunner(HipContent content, TrainingPlan plan) {
  expect(plan.sdkPlan, isNull);
  final script = HipSessionScript(
    lib: loadVoiceLibrary(),
    lang: 'zh',
    steps: plan.steps,
    kits: content.kits,
    restSeconds: plan.transitionSeconds,
  );
  final phases = HipSessionBuilder(
    script: script,
    transitionSeconds: plan.transitionSeconds,
  ).phases(toTrainerPlan(plan));
  return trainer.SessionRunner(trainer.SessionEngine(phases), script);
}

void _expectCountIn(trainer.SessionRunner runner, double workStart) {
  final cutoff = runner.update(workStart - 3);
  expect(_numbers(cutoff), isEmpty);
  expect(
    cutoff.where((event) => event.cue.onBeat && event.cue.clips.isEmpty),
    hasLength(1),
  );

  final three = runner.update(workStart - 2);
  final two = runner.update(workStart - 1);
  expect(_numbers(three), ['n.3']);
  expect(_numbers(two), ['n.2']);
  expect(
    [...three, ...two]
        .where((event) => event.cue.voiceClips.any((c) => c.startsWith('n.')))
        .every((event) => event.cue.onBeat),
    isTrue,
  );
}

void _expectFirstBeat(trainer.SessionRunner runner, double at) {
  final fired = runner.update(at);
  expect(_numbers(fired), ['n.1']);
  final count = fired.singleWhere((event) => event.cue.clips.contains('n.1'));
  expect(count.time, closeTo(at, 1e-8));
  expect(count.cue.onBeat, isTrue);
  expect(
    fired.expand((event) => event.cue.voiceClips),
    isNot(anyElement(anyOf('p.go', 'p.go_right', 'p.again'))),
  );
  final engine = runner.engine;
  expect(engine.phase.repAt(engine.elapsedIn(at)), 1);
}

void main() {
  final content = loadContent();
  final planner = TrainingPlanner(content);
  const profile = TrainingProfile();

  test(
    'local single practice starts at one and holds the beat across pause',
    () {
      final plan = planner.singlePlan(
        content.drill('h-squat'),
        const LibraryDose(reps: 4),
        profile,
      )!;
      final runner = _localRunner(content, plan);
      final engine = runner.engine;
      final start = engine.phase.seconds;
      _expectCountIn(runner, start);
      _expectFirstBeat(runner, start);

      // The published kit has a 4 s cycle and a separate 1 s lead.
      const cycle = 4.0;
      expect(engine.phase.reps, 4);
      expect(engine.phase.repBeatSeconds, cycle);
      expect(engine.phase.seconds, 4 * cycle);

      final pausedAt = start + 1;
      expect(_numbers(runner.update(pausedAt)), isEmpty);
      expect(_numbers(runner.update(pausedAt)), isEmpty);
      expect(engine.phase.repAt(engine.elapsedIn(pausedAt)), 1);

      for (var rep = 2; rep <= 4; rep++) {
        final beatAt = start + (rep - 1) * cycle;
        final before = beatAt - .001;
        expect(_numbers(runner.update(before)), isEmpty);
        expect(engine.phase.repAt(engine.elapsedIn(before)), rep - 1);
        expect(_numbers(runner.update(beatAt)), ['n.$rep']);
        expect(engine.phase.repAt(engine.elapsedIn(beatAt)), rep);
      }

      expect(_numbers(runner.update(start + 4 * cycle - .001)), isEmpty);
      expect(engine.phase.isWork, isTrue);
      expect(_numbers(runner.update(start + 4 * cycle)), isEmpty);
      expect(engine.done, isTrue);
      expect(engine.visits.last.seconds, 4 * cycle);
    },
  );

  test(
    'saved local plan counts each set and counts in after side and rest',
    () {
      final plan = planner.customPlan(
        const CustomRoutine(
          id: 'legacy-counted',
          name: 'Legacy counted',
          restSeconds: 15,
          steps: [
            CustomStep('glute-max-A', reps: 3, sets: 2),
            CustomStep('h-squat', reps: 3),
          ],
        ),
        profile,
      )!;
      final runner = _localRunner(content, plan);
      final engine = runner.engine;
      final start = engine.phase.seconds;
      _expectCountIn(runner, start);
      _expectFirstBeat(runner, start);
      expect(engine.phase.side, trainer.Side.right);
      expect(engine.phase.set, 1);

      // This old plan uses contiguous sets on a side.
      final rightSecond = start + engine.phase.seconds;
      _expectFirstBeat(runner, rightSecond);
      expect(engine.phase.side, trainer.Side.right);
      expect(engine.phase.set, 2);

      final switchAt = rightSecond + engine.phase.seconds;
      expect(_numbers(runner.update(switchAt)), isEmpty);
      expect(engine.phase.kind, trainer.PhaseKind.switchSide);
      final leftStart = switchAt + engine.phase.seconds;
      _expectCountIn(runner, leftStart);
      _expectFirstBeat(runner, leftStart);
      expect(engine.phase.side, trainer.Side.left);
      expect(engine.phase.set, 1);

      final leftSecond = leftStart + engine.phase.seconds;
      _expectFirstBeat(runner, leftSecond);
      expect(engine.phase.side, trainer.Side.left);
      expect(engine.phase.set, 2);

      final restAt = leftSecond + engine.phase.seconds;
      expect(_numbers(runner.update(restAt)), isEmpty);
      expect(engine.phase.kind, trainer.PhaseKind.rest);
      expect(engine.phase.seconds, 15);
      final nextStart = restAt + engine.phase.seconds;
      _expectCountIn(runner, nextStart);
      _expectFirstBeat(runner, nextStart);
      expect(engine.phase.exerciseId, 'h-squat');
    },
  );

  test('timed local single keeps its countdown and separate start call', () {
    final plan = planner.singlePlan(
      content.drill('s-pigeon'),
      const LibraryDose(seconds: 35),
      profile,
    )!;
    final runner = _localRunner(content, plan);
    final engine = runner.engine;
    final start = engine.phase.seconds;
    for (var number = 3; number >= 1; number--) {
      final fired = runner.update(start - number);
      expect(_numbers(fired), ['n.$number']);
      expect(fired.any((event) => event.cue.onBeat), isFalse);
    }
    final first = runner.update(start);
    expect(_numbers(first), isEmpty);
    expect(
      first.expand((event) => event.cue.voiceClips),
      contains(content.kit('s-pigeon')!.voice.go),
    );
    expect(engine.phase.startsRepsOnBeat, isFalse);
    expect(engine.phase.repAt(0), isNull);
  });

  test('manual completion keeps the existing self-paced set behavior', () {
    const id = 'h-squat';
    final script = HipSessionScript(
      lib: loadVoiceLibrary(),
      lang: 'zh',
      steps: const [],
      kits: content.kits,
      useSdkPhases: true,
    );
    final plan = coach.TrainingPlan(
      id: 'manual',
      source: 'template',
      title: 'Manual',
      goal: 'training',
      scene: 'home',
      level: 1,
      targetMinutes: 1,
      blocks: [
        coach.PlanBlock(
          id: 'manual',
          name: 'Manual',
          type: coach.BlockType.main,
          items: const [
            coach.PlanItem(
              exerciseId: id,
              mode: coach.DoseMode.reps,
              sets: 1,
              reps: 4,
              perSide: false,
              restSeconds: 0,
            ),
          ],
        ),
      ],
    );
    final phases = trainer.SessionBuilder(
      rhythms: const {id: trainer.Rhythm.selfPacedReps},
      prepSeconds: 15,
    ).phases(plan);
    final engine = trainer.SessionEngine(phases);
    final runner = trainer.SessionRunner(engine, script);
    final start = engine.phase.seconds;
    for (var number = 3; number >= 1; number--) {
      expect(_numbers(runner.update(start - number)), ['n.$number']);
    }
    expect(_numbers(runner.update(start)), isEmpty);
    expect(engine.awaitingCompletion, isTrue);
    expect(engine.phase.startsRepsOnBeat, isFalse);
    expect(_numbers(runner.update(start + 120)), isEmpty);
    expect(engine.awaitingCompletion, isTrue);
    runner.completeSet(start + 120);
    expect(engine.done, isTrue);
    expect(engine.visits.last.exit, trainer.PhaseExit.completed);
  });
}
