import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiplab/hip/control/hip_store.dart';
import 'package:hiplab/hip/data/hip_public_media.dart';
import 'package:hiplab/hip/domain/hip_models.dart';
import 'package:hiplab/hip/domain/hip_session.dart';
import 'package:hiplab/hip/ui/hip_app.dart';
import 'package:hiplab/hip/ui/hip_player_page.dart';
import 'package:hiplab/hip/voice/hip_voice.dart';
import 'package:hiplab/hip/voice/voice_library.dart';
import 'package:hiplab/hip/voice/voice_queue.dart';
import 'package:ugk_trainer_runtime/ugk_trainer.dart' as trainer;

import 'hip_domain_test.dart' show MemoryStorage, loadContent;
import 'public_media_fixture.dart';
import 'trainer_test_pump.dart';

void main() {
  testWidgets(
    'notification and headset commands share the HipLab player pain guard',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const firstId = 's-pigeon';
      const secondId = 's-butterfly';
      const channel = trainer.TrainingKeepAlive.channel;
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final content = loadContent();
      final store = HipStore(content: content, storage: MemoryStorage());
      await store.initialize();
      store
        ..safety = {'pregnancy': false, 'surgery': false, 'acute': false}
        ..identity = HipIdentity.office;
      final plan = TrainingPlan(
        routines: const [],
        steps: [
          for (final id in [firstId, secondId])
            PlanStep(
              drill: content.drill(id),
              dose: '20 秒',
              seconds: 20,
              sided: false,
              kitDose: const KitDose(seconds: 20),
              alternative: content.drill(id).alternative,
            ),
        ],
        transitionSeconds: 15,
        source: PlanSource.custom,
        refId: 'system-controls-test',
        name: '系统训练控制',
      );
      final voice = HipVoice(
        lib: VoiceLibrary.empty,
        output: const MutedVoiceOutput(),
        settingsOf: () => const VoiceSettings(),
      );
      await tester.pumpWidget(
        HipApp(
          mediaPolicy: installPublicMediaFixture().policy,
          store: store,
          videoEnabled: false,
        ),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) =>
                HipPlayerPage(store: store, plan: plan, trainingVoice: voice),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final player = tester.widget<trainer.TrainerPlayer>(
        find.byType(trainer.TrainerPlayer),
      );

      Map<Object?, Object?> args(MethodCall call) =>
          call.arguments as Map<Object?, Object?>;
      final start = args(calls.firstWhere((call) => call.method == 'start'));
      final session = start['session'];
      Map<Object?, Object?> playback() =>
          args(
                calls.lastWhere((call) => call.method == 'setPlaybackState'),
              )['playback']
              as Map<Object?, Object?>;
      bool playing() => tester
          .widget<trainer.UgkPlayPauseButton>(
            find.byType(trainer.UgkPlayPauseButton),
          )
          .isPlaying;
      Future<void> command(String name) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('mediaControl', {'session': session, 'command': name}),
          ),
          (_) {},
        );
        await tester.pump();
      }

      expect(start['mediaPlayback'], isTrue);
      expect(start['icon'], 'mipmap/ic_launcher_monochrome');
      expect(
        player.drillOf(firstId)?.thumbnailAsset,
        HipPublicMedia.thumbnailAssetFor(firstId),
      );
      expect(player.drillOf(firstId)?.thumbnailAsset, isNotNull);
      final firstNotice = start['playback'] as Map<Object?, Object?>;
      expect(firstNotice['title'], player.drillOf(firstId)?.name);
      expect(firstNotice['artworkKey'], firstId);
      await tester.tap(find.byKey(const ValueKey('skip')));
      await tester.pump(const Duration(milliseconds: 400));
      for (
        var i = 0;
        i < 60 && !calls.any((call) => call.method == 'setArtwork');
        i++
      ) {
        // The real bundled thumbnail is decoded by the image engine.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      final artwork = args(
        calls.firstWhere((call) => call.method == 'setArtwork'),
      );
      expect(artwork['session'], session);
      expect(artwork['artworkKey'], firstId);
      expect(
        artwork['artwork'],
        isA<Uint8List>().having(
          (bytes) => bytes.length,
          'PNG length',
          greaterThan(8),
        ),
      );

      await tester.pump(const Duration(seconds: 2));
      await command('pause');
      expect(playing(), isFalse);
      expect(playback()['artworkKey'], firstId);
      expect(playback()['durationMs'], 20000);
      expect(playback()['positionMs'], greaterThanOrEqualTo(2000));
      await command('previous');
      expect(playback()['positionMs'], 0);
      expect(playing(), isFalse);
      await command('resume');
      expect(playing(), isTrue);
      await command('toggle');
      expect(playing(), isFalse);
      await command('toggle');
      expect(playing(), isTrue);
      await command('next');
      expect(
        playback()['artworkKey'],
        firstId,
        reason: 'Rest keeps the completed exercise artwork.',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await command('next');
      expect(playback()['title'], player.drillOf(secondId)?.name);
      expect(playback()['artworkKey'], secondId);

      final discomfort = find.byKey(const ValueKey('discomfort'));
      await pumpTrainerControl(tester, discomfort);
      await tester.tap(discomfort.hitTestable());
      await pumpPainSheet(tester);
      expect(playing(), isFalse);
      final paused = playback();
      expect(paused['paused'], isTrue);
      for (final unsafe in ['resume', 'toggle', 'previous', 'next']) {
        await command(unsafe);
        await tester.pump(const Duration(milliseconds: 300));
        expect(playing(), isFalse, reason: unsafe);
        expect(playback(), same(paused), reason: unsafe);
        expect(find.byKey(const ValueKey('pain-pinch')), findsOneWidget);
      }
      expect(store.sessions, isEmpty);

      await tester.tap(find.byKey(const ValueKey('pain-pinch')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(playing(), isTrue);
      expect(playback()['artworkKey'], secondId);
      expect(store.painEvents.single.type, 'pain');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(
        calls
            .where((call) => call.method == 'stop')
            .map((call) => args(call)['session']),
        contains(session),
      );
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
