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

trainer.SessionRunner _localRunner(
  HipContent content,
  TrainingPlan plan, {
  String language = 'zh',
}) {
  expect(plan.sdkPlan, isNull);
  final script = HipSessionScript(
    lib: loadVoiceLibrary(),
    lang: language,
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

List<String> _clips(List<trainer.FiredCue> fired) => [
  for (final event in fired) ...event.cue.voiceClips,
];

const _minimumCountIn = trainer.SessionBuilder.minimumCountedLeadInSeconds;

void _expectCountIn(
  trainer.SessionRunner runner,
  double workStart, {
  String language = 'zh',
}) {
  final first = runner.update(workStart - _minimumCountIn);
  final engine = runner.engine;
  final cues = runner.cues.where((cue) => cue.onBeat).toList();
  expect(cues.expand((cue) => cue.voiceClips), ['n.3', 'n.2', 'n.1', 'p.go']);
  final heard = <trainer.FiredCue>[...first.where((event) => event.cue.onBeat)];
  for (final cue in cues) {
    final at = engine.phaseStart + cue.at;
    heard.addAll(runner.update(at).where((event) => event.cue.onBeat));
  }
  expect(_clips(heard), ['n.3', 'n.2', 'n.1', 'p.go']);
  final go = heard.last;
  final duration = loadVoiceLibrary().seconds('p.go', lang: language);
  expect(go.time + duration, lessThanOrEqualTo(workStart));
}

void _expectFirstBeat(trainer.SessionRunner runner, double at) {
  final fired = runner.update(at);
  expect(_numbers(fired), ['n.1']);
  final first = fired.singleWhere((event) => event.cue.clips.contains('n.1'));
  expect(first.time, closeTo(at, 1e-8));
  expect(first.cue.onBeat, isTrue);
  expect(
    _clips(fired),
    isNot(anyElement(anyOf('p.go', 'p.go_right', 'p.again'))),
  );
  final engine = runner.engine;
  expect(engine.phase.repAt(engine.elapsedIn(at)), 1);
}

void main() {
  final content = loadContent();
  final planner = TrainingPlanner(content);
  const profile = TrainingProfile();

  for (final language in ['zh', 'en']) {
    test(
      'local practice starts with one and keeps the eighth count ($language)',
      () {
        final plan = planner.singlePlan(
          content.drill('h-squat'),
          const LibraryDose(reps: 8),
          profile,
        )!;
        final runner = _localRunner(content, plan, language: language);
        final engine = runner.engine;
        final start = engine.phase.seconds;
        _expectCountIn(runner, start, language: language);
        _expectFirstBeat(runner, start);

        // The squat kit has a 4 s cycle and a separate 1 s legacy lead.
        const cycle = 4.0;
        expect(engine.phase.reps, 8);
        expect(engine.phase.repBeatSeconds, cycle);
        expect(engine.phase.seconds, 8 * cycle);

        final pausedAt = start + 1;
        expect(_numbers(runner.update(pausedAt)), isEmpty);
        expect(_numbers(runner.update(pausedAt)), isEmpty);
        expect(engine.phase.repAt(engine.elapsedIn(pausedAt)), 1);

        final reminder = runner.cues.singleWhere(
          (cue) => cue.voiceClips.contains('p.last_rep'),
        );
        final lib = loadVoiceLibrary();
        expect(
          reminder.at,
          greaterThanOrEqualTo(6 * cycle + lib.seconds('n.7', lang: language)),
        );
        expect(
          reminder.at + lib.seconds('p.last_rep', lang: language),
          lessThanOrEqualTo(7 * cycle),
        );
        for (var rep = 2; rep <= 8; rep++) {
          final beatAt = start + (rep - 1) * cycle;
          if (rep == 8) {
            final warning = runner.update(start + reminder.at);
            expect(_clips(warning), contains('p.last_rep'));
            expect(_numbers(warning), isEmpty);
          }
          final before = beatAt - .001;
          expect(_numbers(runner.update(before)), isEmpty);
          expect(engine.phase.repAt(engine.elapsedIn(before)), rep - 1);
          final fired = runner.update(beatAt);
          expect(_numbers(fired), ['n.$rep']);
          expect(_clips(fired), isNot(contains('p.last_rep')));
          expect(engine.phase.repAt(engine.elapsedIn(beatAt)), rep);
        }

        final justBeforeEnd = runner.update(start + 8 * cycle - .001);
        expect(_clips(justBeforeEnd), isNot(contains('p.last_rep')));
        expect(engine.phase.isWork, isTrue);
        final end = runner.update(start + 8 * cycle);
        expect(_numbers(end), isEmpty);
        expect(_clips(end), isNot(contains('p.last_rep')));
        expect(engine.done, isTrue);
        expect(engine.visits.last.seconds, 8 * cycle);
      },
    );
  }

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

      // The counted lead-in adds time between sets and preserves each beat.
      final rightSecond = start + engine.phase.seconds + _minimumCountIn;
      _expectCountIn(runner, rightSecond);
      expect(engine.phase.kind, trainer.PhaseKind.rest);
      expect(engine.phase.seconds, _minimumCountIn);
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

      final leftSecond = leftStart + engine.phase.seconds + _minimumCountIn;
      _expectCountIn(runner, leftSecond);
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

  test(
    'preparation skip plays Go immediately then one without a countdown',
    () {
      final plan = planner.singlePlan(
        content.drill('h-squat'),
        const LibraryDose(reps: 5),
        profile,
      )!;
      final runner = _localRunner(content, plan);
      const skippedAt = 3.0;

      runner.skip(skippedAt);
      expect(runner.engine.inSkippedCountIn, isTrue);
      expect(_clips(runner.update(skippedAt)), ['p.go']);
      expect(_clips(runner.update(skippedAt + .2)), isEmpty);

      final workStart = skippedAt + runner.engine.phase.seconds;
      expect(
        workStart - skippedAt,
        greaterThanOrEqualTo(loadVoiceLibrary().seconds('p.go')),
      );
      _expectFirstBeat(runner, workStart);
      expect(runner.engine.inSkippedCountIn, isFalse);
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
