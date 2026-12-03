import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:ugk_trainer_runtime/ugk_trainer.dart' as trainer;

/// Enabled only in the on-device timing verification build.
const hipRepTimingTrace = bool.fromEnvironment('HIP_REP_TIMING_TRACE');

class HipRepTimingVoiceOutput extends trainer.JustAudioVoiceOutput {
  void Function() _traceStart(
    List<String> assets,
    void Function()? onStarted,
  ) => () {
    final names = assets.map(
      (asset) => Uri.tryParse(asset)?.pathSegments.lastOrNull ?? 'clip',
    );
    debugPrintSynchronously('HipRepTiming voice=${names.join(",")}');
    onStarted?.call();
  };

  @override
  Future<void> speakReportingStart(
    List<String> assets,
    void Function() onStarted,
  ) => super.speakReportingStart(assets, _traceStart(assets, onStarted));

  @override
  Future<void> speakBefore(
    List<String> assets,
    Duration latestStartDelay, {
    void Function()? onStarted,
  }) => super.speakBefore(
    assets,
    latestStartDelay,
    onStarted: _traceStart(assets, onStarted),
  );

  @override
  Future<void> stopSpeech() {
    debugPrintSynchronously('HipRepTiming stopSpeech');
    return super.stopSpeech();
  }
}

/// Reads the number that was actually rendered by the shared SDK widget.
void traceHipRepDisplay(BuildContext context) {
  (Object, String, String, bool)? previous;
  void visit(Element element) {
    final widget = element.widget;
    if (widget is trainer.TrainerV1PhaseCountdown) {
      final frame = (widget.phase, widget.value, widget.unit, widget.dim);
      if (frame != previous) {
        previous = frame;
        debugPrintSynchronously(
          'HipRepTiming frame=${widget.phase} value=${widget.value} '
          'unit=${widget.unit} paused=${widget.dim}',
        );
      }
      return;
    }
    element.visitChildren(visit);
  }

  void sample(Duration _) {
    if (!context.mounted) return;
    context.visitChildElements(visit);
    WidgetsBinding.instance.addPostFrameCallback(sample);
  }

  WidgetsBinding.instance.addPostFrameCallback(sample);
}
