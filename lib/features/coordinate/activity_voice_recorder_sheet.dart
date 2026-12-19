import 'package:onespace/theme/space_icon.dart';

import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'activity_voice_rules.dart';
import 'activity_voice_service.dart';

import 'package:onespace/l10n/phrases.dart';

/// Record → Stop → Preview → Send or Discard.
/// No recording starts until the user explicitly taps Record and grants mic
/// permission. The draft stays on the device when an upload fails.
class ActivityVoiceRecorderSheet extends StatefulWidget {
  const ActivityVoiceRecorderSheet({
    super.key,
    required this.activityId,
    required this.destination,
    this.parentComponentId,
    this.replyToCommentId,
    this.relatedComponentId,
    this.contextLabel,
  });

  final String activityId;
  final VoiceDestination destination;
  final String? parentComponentId;
  final String? replyToCommentId;
  final String? relatedComponentId;
  final String? contextLabel;

  @override
  State<ActivityVoiceRecorderSheet> createState() =>
      _ActivityVoiceRecorderSheetState();
}

class _ActivityVoiceRecorderSheetState extends State<ActivityVoiceRecorderSheet>
    with WidgetsBindingObserver {
  final recorder = AudioRecorder();
  final preview = AudioPlayer();
  Timer? ticker;
  DateTime? startedAt;
  String? draftPath;
  bool recording = false;
  bool sending = false;
  bool busy = false;
  bool previewReady = false;
  bool foreground = true;
  int seconds = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The microphone button that opened this sheet IS the user's explicit
    // Record action. No redundant second 'Record' tap is required.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(startRecording());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground && recording) {
      // Never keep capturing audio after the app leaves the foreground.
      unawaited(stopRecording());
    }
  }

  Future<void> startRecording() async {
    if (recording || busy || sending) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!await recorder.hasPermission()) {
        throw const FormatException(
          'Microphone permission is required to record a voice note.',
        );
      }
      if (!mounted || !foreground) return;
      await deleteDraft();
      final folder = await getTemporaryDirectory();
      final path = '${folder.path}/onespace-${const Uuid().v4()}.m4a';
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted) {
        await recorder.cancel();
        return;
      }
      setState(() {
        draftPath = path;
        startedAt = DateTime.now();
        seconds = 0;
        recording = true;
        previewReady = false;
      });
      ticker?.cancel();
      ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !recording || startedAt == null) return;
        final elapsed = DateTime.now().difference(startedAt!).inSeconds;
        if (elapsed >= ActivityVoiceRules.maxSeconds) {
          unawaited(stopRecording());
        } else {
          setState(() => seconds = elapsed);
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = 'Could not start recording: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> stopRecording() async {
    if (!recording || busy || sending) return;
    setState(() => busy = true);
    ticker?.cancel();
    try {
      final path = await recorder.stop();
      final elapsed = startedAt == null
          ? 0
          : DateTime.now().difference(startedAt!).inSeconds;
      if (mounted) {
        setState(() {
          recording = false;
          draftPath = path;
          seconds = elapsed < 0
              ? 0
              : (elapsed > ActivityVoiceRules.maxSeconds
                    ? ActivityVoiceRules.maxSeconds
                    : elapsed);
          if (path == null || elapsed < 1) {
            error = 'Record at least one second before sending.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          recording = false;
          error = 'Could not stop recording: $e';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> togglePreview() async {
    final path = draftPath;
    if (path == null || recording || sending || busy) return;
    try {
      if (preview.playing) {
        await preview.pause();
      } else {
        if (!previewReady) {
          await preview.setFilePath(path);
          previewReady = true;
        }
        if (preview.processingState == ProcessingState.completed) {
          await preview.seek(Duration.zero);
        }
        unawaited(preview.play());
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to preview this recording.');
    }
  }

  Future<void> deleteDraft() async {
    await preview.stop();
    previewReady = false;
    final path = draftPath;
    draftPath = null;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> discardAndClose() async {
    if (sending || busy) return;
    setState(() => busy = true);
    ticker?.cancel();
    try {
      if (recording) {
        await recorder.cancel();
        recording = false;
      }
      await deleteDraft();
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) setState(() => error = 'Unable to discard recording: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendVoice() async {
    final path = draftPath;
    if (path == null || recording || busy || sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final bytes = await File(path).readAsBytes();
      ActivityVoiceRules.validate(bytes, seconds);
      await ActivityVoiceService(Supabase.instance.client).send(
        bytes: bytes,
        seconds: seconds,
        activityId: widget.activityId,
        destination: widget.destination,
        parentComponentId: widget.parentComponentId,
        replyToCommentId: widget.replyToCommentId,
        relatedComponentId: widget.relatedComponentId,
      );
      await deleteDraft();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      // Keep the local file intact; user can retry or explicitly discard it.
      if (mounted) {
        setState(() => error = 'Unable to send. Retry or discard. $e');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _deleteIfExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Temporary local files may already be removed by the OS.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    if (recording) unawaited(recorder.cancel());
    unawaited(recorder.dispose());
    unawaited(preview.dispose());
    final path = draftPath;
    if (path != null) {
      unawaited(_deleteIfExists(path));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = draftPath != null && !recording && seconds >= 1;
    final isComment = widget.destination == VoiceDestination.comment;
    final title = isComment ? 'Voice message' : 'Activity recording';
    final status = busy
        ? 'Opening microphone…'
        : recording
        ? 'Recording… tap Stop to finish'
        : ready
        ? 'Ready to send · preview optional'
        : error == null
        ? 'Tap microphone to record'
        : 'Try again';

    return PopScope(
      canPop: false,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            8,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 12,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: recording
                            ? Theme.of(context).colorScheme.errorContainer
                            : Theme.of(context).colorScheme.primaryContainer,
                      ),
                      child: SpaceIcon(
                        recording
                            ? Icons.graphic_eq_rounded
                            : Icons.mic_rounded,
                        size: 22,
                        color: recording
                            ? Theme.of(context).colorScheme.onErrorContainer
                            : Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),

                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tt(title),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: tt('Discard voice recording'),
                      onPressed: sending || busy ? null : discardAndClose,
                      icon: const SpaceIcon(Icons.close),
                    ),
                  ],
                ),
                if (widget.contextLabel case final String contextLabel)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      tt(contextLabel),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                Text(tt(status), style: Theme.of(context).textTheme.bodySmall),
                if (recording) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 25; i++)
                        Container(
                          width: 3,
                          height: 8 + (i % 5) * 5,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.error
                                .withValues(alpha: .65),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    SpaceIcon(
                      recording
                          ? Icons.fiber_manual_record
                          : ready
                          ? Icons.check_circle_outline
                          : Icons.mic_none_outlined,
                      size: 20,
                      color: recording
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tt(ActivityVoiceRules.durationLabel(seconds)),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    if (recording)
                      FilledButton.icon(
                        onPressed: busy ? null : stopRecording,
                        icon: const SpaceIcon(Icons.stop_rounded),
                        label: Text(tt('Stop')),
                      )
                    else if (ready)
                      FilledButton.icon(
                        onPressed: sending ? null : sendVoice,
                        icon: sending
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const SpaceIcon(Icons.send_rounded),
                        label: Text(tt(sending ? tt('Sending…') : tt('Send'))),
                      )
                    else
                      FilledButton.icon(
                        onPressed: busy ? null : startRecording,
                        icon: const SpaceIcon(Icons.mic_rounded),
                        label: Text(tt('Try again')),
                      ),
                  ],
                ),
                if (ready) ...[
                  const SizedBox(height: 7),
                  StreamBuilder<PlayerState>(
                    stream: preview.playerStateStream,
                    builder: (context, snapshot) => Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: sending ? null : togglePreview,
                          icon: SpaceIcon(
                            snapshot.data?.playing == true
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(
                            tt(
                              snapshot.data?.playing == true
                                  ? 'Pause'
                                  : 'Preview',
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          tt('Up to 2 min'),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 7),
                  Text(
                    tt(error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
