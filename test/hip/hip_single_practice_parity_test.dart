import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/control/hip_store.dart';
import 'package:hiplab/hip/data/hip_action_scope.dart';
import 'package:hiplab/hip/data/hip_content_loader.dart';
import 'package:hiplab/hip/data/hip_public_catalog.dart';
import 'package:hiplab/hip/data/hip_shared_library.dart';
import 'package:hiplab/hip/domain/hip_session.dart';
import 'package:hiplab/hip/trainer/hip_sdk_session_builder.dart';
import 'package:hiplab/hip/ui/hip_player_page.dart';
import 'package:hiplab/hip/ui/hip_widgets.dart' show HipMediaPolicy;
import 'package:hiplab/hip/ui/library/library_actions.dart';
import 'package:hiplab/hip/voice/hip_voice.dart';
import 'package:hiplab/hip/voice/voice_library.dart';
import 'package:hiplab/hip/voice/voice_queue.dart';
import 'package:ugk_coach/ugk_coach.dart' as coach;
import 'package:ugk_trainer_runtime/engine.dart'
    show SessionBuilderPlanExecutionTiming;
import 'package:ugk_trainer_runtime/ugk_trainer_runtime.dart' as trainer;

import 'hip_domain_test.dart' show loadContent, MemoryStorage;

void main() {
  testWidgets(
    'HipLab single practice paces the entire curated library as the SDK',
    (tester) async {
      final pack = _pack();
      final content = applyHipPublicTraining(loadContent(), pack);
      final store = HipStore(content: content, storage: MemoryStorage());
      final priorScope = HipSharedLibrary.current;
      HipSharedLibrary.current = hipSharedLibraryForCatalog(content, pack);
      addTearDown(() {
        HipSharedLibrary.current = priorScope;
        store.dispose();
      });
      final actions = LibraryActions(
        store: store,
        startPlan: (_, {from, radius = 0, originColor}) async {},
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).last);
      final mismatches = <String>[];
      for (final id in hiplabBundledLibraryActionIds) {
        final action = pack.tryGet(id)!;
        final app = HipSharedLibrary.planFor(actions, id);
        expect(app, isNotNull, reason: id);
        final sdk =
            trainer.PoseHubSinglePracticePage(
                  action: action,
                  mediaBaseUri: trainer.PoseHubActionLibrary.mediaBaseUriFor(
                    pack,
                  ),
                ).build(context)
                as trainer.TrainerPlayer;
        expect(app!.source, PlanSource.single, reason: id);
        expect(
          app.sdkPlan!.items.single.toJson(),
          sdk.plan.items.single.toJson(),
          reason: id,
        );
        final expected = trainer.SessionBuilder(
          rhythms: sdk.rhythms,
          prepSeconds: 15,
          voiceGuideFor: (_) => action.voiceGuide,
          guideSideSwitchSecondsFor: (_) =>
              coach.PoseHubVoiceGuide.sideSwitchSecondsOfAction(action.raw),
        );
        final actual = hipSdkSessionBuilder(content, singleActionId: id);
        expect(
          actual.voiceGuideFor?.call('different-action'),
          isNull,
          reason: id,
        );
        expect(
          actual.guideSideSwitchSecondsFor?.call('different-action'),
          isNull,
          reason: id,
        );
        expect(
          app.seconds,
          actual.executionTiming(app.sdkPlan!).totalSeconds.ceil(),
          reason: id,
        );
        final expectedPhases = expected.phases(sdk.plan).map(_phase).toList();
        final actualPhases = actual.phases(app.sdkPlan!).map(_phase).toList();
        if (!listEquals(actualPhases, expectedPhases)) {
          mismatches.add(id);
        }
      }
      expect(
        mismatches,
        isEmpty,
        reason: 'SDK phase parity for 288 scoped actions',
      );
    },
  );

  testWidgets(
    'spoken single practice sizes real player prep and switch phases',
    (tester) async {
      const id = 'h-9090-liftoff';
      final pack = _pack();
      final content = applyHipPublicTraining(loadContent(), pack);
      final store = HipStore(content: content, storage: MemoryStorage());
      final priorScope = HipSharedLibrary.current;
      HipSharedLibrary.current = hipSharedLibraryForCatalog(content, pack);
      addTearDown(() {
        HipSharedLibrary.current = priorScope;
        store.dispose();
      });
      final app = HipSharedLibrary.planFor(
        LibraryActions(
          store: store,
          startPlan: (_, {from, radius = 0, originColor}) async {},
        ),
        id,
      )!;
      final raw =
          jsonDecode(File(VoiceLibrary.manifestAsset).readAsStringSync())
              as Map<String, dynamic>;
      (raw['clips'] as Map)['en']['p.welcome'] = 18000;
      final voice = HipVoice(
        lib: VoiceLibrary.fromJson(raw),
        output: const MutedVoiceOutput(),
        settingsOf: () => const VoiceSettings(language: VoiceLanguage.en),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HipMediaPolicy(
            videoEnabled: false,
            child: HipPlayerPage(store: store, plan: app, trainingVoice: voice),
          ),
        ),
      );
      final host = tester.widget<trainer.TrainerPlayer>(
        find.byType(trainer.TrainerPlayer),
      );
      final builder = host.sessionBuilder!;
      final config = host.voice!;
      final script = config.scriptBuilder!(
        config.source,
        config.settings.language,
      );
      final action = pack.tryGet(id)!;
      final reference = trainer.SessionBuilder(
        rhythms: content.publicRhythms,
        prepSeconds: 15,
        switchSecondsFor: script.switchSecondsFor,
        prepSecondsFor: script.prepSecondsFor,
        voiceGuideFor: (_) => action.voiceGuide,
        guideSideSwitchSecondsFor: (_) =>
            coach.PoseHubVoiceGuide.sideSwitchSecondsOfAction(action.raw),
      );
      final played = builder.phases(host.plan);
      expect(played.first.seconds, greaterThan(15));
      expect(
        played
            .where((p) => p.kind == trainer.PhaseKind.switchSide)
            .single
            .seconds,
        10,
      );
      expect(
        played.map(_phase).toList(),
        reference.phases(host.plan).map(_phase).toList(),
      );
      expect(
        builder.executionTiming(host.plan).totalSeconds,
        greaterThan(app.seconds),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

coach.PoseHubAppTestCatalog _pack() => coach.PoseHubAppTestCatalog.fromBytes(
  File(hipPublicCatalogAsset).readAsBytesSync(),
  semanticCatalogBytes: File(hipPublicSemanticsAsset).readAsBytesSync(),
);

Object _phase(trainer.SessionPhase phase) => (
  phase.kind,
  phase.side,
  phase.set,
  phase.sets,
  phase.reps,
  phase.seconds,
  phase.repSeconds,
  phase.repCountTiming,
  phase.voiceGuideSetExit,
  phase.afterGuidedSet,
);
