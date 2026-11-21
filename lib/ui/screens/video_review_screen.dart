// Set video review: slow motion, frame-by-frame steps and timestamped marks,
// plus the sheet that records, shares and removes a set's clip.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/cloud.dart';
import '../../core/models.dart';
import '../../core/store.dart';
import '../../core/videos.dart';
import '../../l10n/l10n.dart';
import '../motion.dart';
import '../theme.dart';
import '../widgets.dart';

/// One frame at 30 fps, the usual phone recording rate.
const _frame = Duration(milliseconds: 33);
const _speeds = [0.25, 0.5, 1.0];
const kMarkPresets = ['Depth', 'Lockout', 'Bar off chest', 'Press command', 'Soft knees', 'Hitch', 'Bar speed'];

String fmtClip(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  final cs = (d.inMilliseconds % 1000) ~/ 10;
  return '$m:${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}

// ======================================================================
// Viewer
// ======================================================================

class VideoReviewScreen extends StatefulWidget {
  final String title;

  /// A file on this phone, or a link to a shared clip (exactly one of them).
  final String? file;
  final String? url;
  final List<VideoMark> marks;

  /// Null makes the marks read-only (a coach watching an athlete's clip).
  final ValueChanged<List<VideoMark>>? onMarksChanged;
  final ValueChanged<int>? onDuration;

  const VideoReviewScreen({
    super.key,
    required this.title,
    this.file,
    this.url,
    this.marks = const [],
    this.onMarksChanged,
    this.onDuration,
  });

  @override
  State<VideoReviewScreen> createState() => _VideoReviewScreenState();
}

class _VideoReviewScreenState extends State<VideoReviewScreen> {
  late final VideoPlayerController ctl;
  late List<VideoMark> marks = [...widget.marks]..sort((a, b) => a.ms.compareTo(b.ms));
  double speed = 1.0;
  bool ready = false;
  String? error;

  bool get editable => widget.onMarksChanged != null;

  @override
  void initState() {
    super.initState();
    ctl = widget.url != null
        ? VideoPlayerController.networkUrl(Uri.parse(widget.url!))
        : VideoPlayerController.file(File(widget.file!));
    ctl.addListener(_tick);
    ctl.initialize().then((_) async {
      await ctl.setLooping(true);
      if (!mounted) return;
      setState(() => ready = true);
      widget.onDuration?.call(ctl.value.duration.inMilliseconds);
    }).catchError((Object _) {
      if (mounted) setState(() => error = 'This video could not be played.');
    });
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ctl.removeListener(_tick);
    ctl.dispose();
    super.dispose();
  }

  Duration get _pos => ctl.value.position;
  Duration get _len => ctl.value.duration;

  Future<void> _toggle() async {
    if (!ready) return;
    ctl.value.isPlaying ? await ctl.pause() : await ctl.play();
  }

  Future<void> _seek(Duration d) async {
    final clamped = d < Duration.zero ? Duration.zero : (d > _len ? _len : d);
    await ctl.seekTo(clamped);
  }

  Future<void> _step(int frames) async {
    if (!ready) return;
    if (ctl.value.isPlaying) await ctl.pause();
    await _seek(_pos + _frame * frames);
  }

  Future<void> _setSpeed(double s) async {
    setState(() => speed = s);
    await ctl.setPlaybackSpeed(s);
  }

  Future<void> _addMark(String label) async {
    var text = label;
    if (label == 'Other') {
      final t = await promptText(context, title: 'Add a mark', label: 'What happens here?', action: 'Add');
      if (t == null || t.trim().isEmpty) return;
      text = t.trim();
    }
    if (ctl.value.isPlaying) await ctl.pause();
    setState(() {
      marks = [...marks, VideoMark(ms: _pos.inMilliseconds, label: text)]..sort((a, b) => a.ms.compareTo(b.ms));
    });
    widget.onMarksChanged?.call(marks);
  }

  void _removeMark(VideoMark m) {
    setState(() => marks = marks.where((x) => !identical(x, m)).toList());
    widget.onMarksChanged?.call(marks);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final v = ctl.value;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
      ),
      body: Column(children: [
        Expanded(
          child: Center(
            child: error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(tr(context, error!), style: const TextStyle(color: Colors.white70)),
                  )
                : !ready
                    ? const CircularProgressIndicator(color: Colors.white)
                    : GestureDetector(
                        onTap: _toggle,
                        child: Stack(alignment: Alignment.center, children: [
                          AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(ctl)),
                          AnimatedOpacity(
                            opacity: v.isPlaying ? 0 : 1,
                            duration: kMotionFast,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                              child: const Icon(Icons.play_arrow, color: Colors.white, size: 40),
                            ),
                          ),
                          PositionedDirectional(
                            top: 10,
                            start: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                              child: Text(
                                '${fmtClip(_pos)}${speed == 1 ? '' : '  ${speed}×'}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontFeatures: kTabular),
                              ),
                            ),
                          ),
                        ]),
                      ),
          ),
        ),
        Material(
          color: p.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Timeline(
                  position: _pos,
                  length: _len,
                  marks: marks,
                  enabled: ready,
                  onSeek: (d) => _seek(d),
                ),
                Row(children: [
                  Text(fmtClip(_pos), style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: kTabular)),
                  const Spacer(),
                  Text(fmtClip(_len), style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: kTabular)),
                ]),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    tooltip: tr(context, 'Back one frame'),
                    onPressed: ready ? () => _step(-1) : null,
                    icon: const Icon(Icons.skip_previous),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(14)),
                    onPressed: ready ? _toggle : null,
                    child: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: tr(context, 'Forward one frame'),
                    onPressed: ready ? () => _step(1) : null,
                    icon: const Icon(Icons.skip_next),
                  ),
                  const SizedBox(width: 12),
                  SegmentedButton<double>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [for (final s in _speeds) ButtonSegment(value: s, label: Text('$s×'.replaceAll('.0×', '×')))],
                    selected: {speed},
                    onSelectionChanged: ready ? (s) => _setSpeed(s.first) : null,
                  ),
                ]),
                if (editable) ...[
                  const SizedBox(height: 6),
                  T('MARK THIS MOMENT', style: eyebrowStyle(context)),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 38,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final l in [...kMarkPresets, 'Other'])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ActionChip(label: Text(tr(context, l)), onPressed: ready ? () => _addMark(l) : null),
                        ),
                    ]),
                  ),
                ],
                if (marks.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: ListView(shrinkWrap: true, children: [
                      for (final m in marks)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(fmtClip(Duration(milliseconds: m.ms)),
                              style: TextStyle(fontWeight: FontWeight.w700, color: p.blue, fontFeatures: kTabular)),
                          title: Text(tr(context, m.label)),
                          onTap: () async {
                            if (ctl.value.isPlaying) await ctl.pause();
                            await _seek(Duration(milliseconds: m.ms));
                          },
                          trailing: editable
                              ? IconButton(
                                  tooltip: tr(context, 'Remove mark'),
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () => _removeMark(m),
                                )
                              : null,
                        ),
                    ]),
                  ),
                ] else if (!editable)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: T('No marks on this clip.', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A scrubber with a tick for each mark.
class _Timeline extends StatelessWidget {
  final Duration position;
  final Duration length;
  final List<VideoMark> marks;
  final bool enabled;
  final ValueChanged<Duration> onSeek;
  const _Timeline({
    required this.position,
    required this.length,
    required this.marks,
    required this.enabled,
    required this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final total = length.inMilliseconds.toDouble();
    final now = position.inMilliseconds.clamp(0, length.inMilliseconds).toDouble();
    const pad = 24.0; // the slider's own side padding
    return SizedBox(
      height: 44,
      child: LayoutBuilder(builder: (context, c) {
        final track = c.maxWidth - pad * 2;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: Slider(
              value: total <= 0 ? 0 : now,
              max: total <= 0 ? 1 : total,
              onChanged: enabled && total > 0 ? (x) => onSeek(Duration(milliseconds: x.round())) : null,
            ),
          ),
          if (total > 0)
            for (final m in marks)
              Positioned(
                left: pad + track * ((rtl ? total - m.ms : m.ms) / total).clamp(0.0, 1.0) - 1.5,
                top: 4,
                child: IgnorePointer(child: Container(width: 3, height: 10, color: p.red)),
              ),
        ]);
      }),
    );
  }
}

// ======================================================================
// The sheet behind each set's camera button
// ======================================================================

/// Opens the viewer for a set's clip (from the phone, or the cloud copy).
Future<void> openSetVideo(BuildContext context, AppStore store, String workoutId, String slotId, int index,
    {required String title}) async {
  final v = store.setVideo(workoutId, slotId, index);
  if (v == null) return;
  final local = await hasLocalFile(v);
  if (!context.mounted) return;
  String? url;
  if (!local) {
    if (!v.shared) {
      if (context.mounted) toast(context, 'This clip was recorded on another phone.');
      return;
    }
    try {
      url = await CloudScope.read(context).setVideoUrl(v.remote);
    } catch (_) {
      if (context.mounted) toast(context, 'Could not reach the server. Check your internet connection.');
      return;
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => VideoReviewScreen(
      title: title,
      file: local ? v.local : null,
      url: url,
      marks: v.marks,
      onMarksChanged: (m) => store.updateSetVideo(workoutId, slotId, index, (x) => x.marks = [...m]),
      onDuration: (ms) {
        if (v.durationMs != ms) store.updateSetVideo(workoutId, slotId, index, (x) => x.durationMs = ms);
      },
    ),
  ));
}

Future<void> showSetVideoSheet(BuildContext context,
    {required String workoutId, required String slotId, required int index, required String title}) async {
  if (!videosSupported) {
    toast(context, 'Set videos work in the Android app.');
    return;
  }
  final store = StoreScope.read(context);
  final cloud = CloudScope.read(context);
  final v = store.setVideo(workoutId, slotId, index);
  final canShare = cloud.signedIn && cloud.coaches.isNotEmpty;

  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final p = Palette.of(ctx);
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(title, style: headingStyle(ctx, size: 18)),
          ),
          if (v == null) ...[
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const T('Record this set'),
              subtitle: T('Up to 60 seconds. Film from the side, with the whole bar in view.',
                  style: TextStyle(color: p.muted, fontSize: 12.5)),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const T('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
          ] else ...[
            ListTile(
              leading: const Icon(Icons.slow_motion_video),
              title: const T('Watch and mark'),
              subtitle: Text(
                tr(ctx, '{n} marks', {'n': v.marks.length}),
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
              onTap: () => Navigator.pop(ctx, 'watch'),
            ),
            if (v.shared)
              ListTile(
                leading: Icon(Icons.cloud_done_outlined, color: p.ok),
                title: const T('Stop sharing with your coach'),
                subtitle: T('Shared: your coach can watch it from this workout.',
                    style: TextStyle(color: p.muted, fontSize: 12.5)),
                onTap: () => Navigator.pop(ctx, 'unshare'),
              )
            else
              ListTile(
                enabled: canShare && v.local.isNotEmpty,
                leading: const Icon(Icons.cloud_upload_outlined),
                title: const T('Share with your coach'),
                subtitle: T(
                    canShare
                        ? 'Uploads this one clip (up to 50 MB) so your coach can watch it.'
                        : 'Connect to a coach first (Athlete tab → Coach).',
                    style: TextStyle(color: p.muted, fontSize: 12.5)),
                onTap: () => Navigator.pop(ctx, 'share'),
              ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const T('Record again'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: p.red),
              title: T('Remove video', style: TextStyle(color: p.red)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
          ],
        ]),
      );
    },
  );
  if (choice == null || !context.mounted) return;

  switch (choice) {
    case 'camera':
    case 'gallery':
      SetVideo? fresh;
      try {
        fresh = await captureSetVideo(camera: choice == 'camera');
      } catch (_) {
        if (context.mounted) toast(context, 'The camera or gallery could not be opened.');
        return;
      }
      if (fresh == null || !context.mounted) return;
      if (v != null) {
        await deleteLocalFile(v);
        if (v.shared) await cloud.removeSetVideo(v.remote);
      }
      store.setSetVideo(workoutId, slotId, index, fresh);
      if (context.mounted) await openSetVideo(context, store, workoutId, slotId, index, title: title);
    case 'watch':
      await openSetVideo(context, store, workoutId, slotId, index, title: title);
    case 'share':
      if (v == null) return;
      showAppDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const AlertDialog(
          content: Row(children: [
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            SizedBox(width: 16),
            Expanded(child: T('Uploading the clip…')),
          ]),
        ),
      );
      String? err;
      try {
        final path = await cloud.uploadSetVideo(v);
        store.updateSetVideo(workoutId, slotId, index, (x) => x.remote = path);
      } catch (e) {
        err = '$e';
      }
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      toast(context, err ?? 'Shared. Your coach can watch it from this workout.');
    case 'unshare':
      if (v == null) return;
      await cloud.removeSetVideo(v.remote);
      store.updateSetVideo(workoutId, slotId, index, (x) => x.remote = '');
      if (context.mounted) toast(context, 'No longer shared. The clip is still on your phone.');
    case 'remove':
      if (v == null) return;
      final ok = await confirmDialog(context,
          title: 'Remove this video?',
          body: 'The clip and its marks are deleted from the app. A copy in your gallery stays there.',
          action: 'Remove',
          danger: true);
      if (!ok) return;
      await deleteLocalFile(v);
      if (v.shared) await cloud.removeSetVideo(v.remote);
      store.setSetVideo(workoutId, slotId, index, null);
  }
}

/// The small camera button at the end of a set row.
class SetVideoButton extends StatelessWidget {
  final String workoutId;
  final String slotId;
  final int index;
  final String title;
  const SetVideoButton({
    super.key,
    required this.workoutId,
    required this.slotId,
    required this.index,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final v = store.setVideo(workoutId, slotId, index);
    return SizedBox(
      width: 32,
      child: IconButton(
        tooltip: tr(context, v == null ? 'Add a video' : 'Video'),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon: AnimatedSwitcher(
          duration: kMotionFast,
          child: Icon(
            v == null ? Icons.videocam_outlined : (v.shared ? Icons.cloud_done : Icons.videocam),
            key: ValueKey(v == null ? 0 : (v.shared ? 2 : 1)),
            size: 20,
            color: v == null ? p.muted : p.blue,
          ),
        ),
        onPressed: () => showSetVideoSheet(context, workoutId: workoutId, slotId: slotId, index: index, title: title),
      ),
    );
  }
}
