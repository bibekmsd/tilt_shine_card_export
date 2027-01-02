import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tilt_shine_card_export/share.dart';
import 'package:widget_motion_export_web_mp4/widget_motion_export_web_mp4.dart';

void main() => runApp(const ExportExampleApp());

class ExportExampleApp extends StatelessWidget {
  const ExportExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'tilt_shine_card_export',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFFE6C35C),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E1012),
      ),
      home: const ExportPage(),
    );
  }
}

enum _Motion { orbit, sway, spin, nod, bounce, float, swing }

enum _Format {
  gif('GIF', 'card.gif', 'image/gif'),
  apng('Animated PNG', 'card.png', 'image/png'),
  mp4('MP4', 'card.mp4', 'video/mp4');

  const _Format(this.label, this.fileName, this.mimeType);

  final String label;
  final String fileName;
  final String mimeType;
}

/// What the card is recorded on. `null` is just the card.
enum _Canvas {
  card('Card only', null),
  square('Square', CardCanvas.square),
  portrait('4:5', CardCanvas.portrait),
  story('Story', CardCanvas.story),
  reel('Reel', CardCanvas.reel);

  const _Canvas(this.label, this._canvas);

  final String label;
  final CardCanvas? _canvas;

  /// Half size for GIF and animated PNG, which get very large.
  CardCanvas? forFormat(_Format format) =>
      (format == _Format.mp4 ? _canvas : _canvas?.scaled(0.5))?.copyWith(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A2E12), _background],
        ),
      );
}

const _background = Color(0xFF0E1012);

/// Whether this example can record MP4: in browsers with WebCodecs.
///
/// For Android, iOS and macOS, add `widget_motion_export_mp4` (Flutter 3.47
/// or later) and choose the encoder at run time:
///
/// ```dart
/// final encoder = kIsWeb ? WebMp4VideoEncoder() : Mp4VideoEncoder();
/// ```
final bool _canRecordMp4 = WebMp4VideoEncoder.isSupported;

class ExportPage extends StatefulWidget {
  const ExportPage({super.key});

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  final _controller = TiltShineController();
  final _sharePngKey = GlobalKey();
  final _shareGifKey = GlobalKey();
  _Motion _motion = _Motion.orbit;
  _Format _format = _Format.gif;
  _Canvas _canvas = _Canvas.card;
  bool _offscreen = false;
  double _seconds = 2;
  double? _progress;

  /// Cancels the recording in progress.
  VoidCallback? _cancel;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  CardMotion get _cardMotion => switch (_motion) {
    _Motion.orbit => CardMotion.orbit(),
    _Motion.sway => CardMotion.sway(),
    _Motion.spin => CardMotion.spin(),
    _Motion.nod => CardMotion.nod(),
    _Motion.bounce => CardMotion.bounce(),
    _Motion.float => CardMotion.float(),
    _Motion.swing => CardMotion.swing(),
  };

  /// Where the share sheet should point: the button that opened it. iPads
  /// need a non-empty rect inside the app's view; see the README.
  Rect? _shareOrigin(GlobalKey button) {
    final box = button.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _onProgress(double p) {
    if (mounted) setState(() => _progress = p);
  }

  /// Waits for [recording], showing its progress and a Cancel button.
  Future<T?> _run<T>(VoidCallback cancel, Future<T> recording) async {
    setState(() {
      _progress = 0;
      _cancel = cancel;
    });
    try {
      return await recording;
    } on CardRecordingCancelled {
      _message('Cancelled.');
      return null;
    } catch (e) {
      _message('Recording failed: $e');
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _cancel = null;
        });
      }
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _record() async {
    final duration = Duration(milliseconds: (_seconds * 1000).round());
    final format = _format;
    final canvas = _canvas.forFormat(format);
    // The same methods record a card that is not on screen.
    final recorder = _offscreen
        ? CardRecorder.offscreen(
            size: _cardSize,
            context: context,
            builder: (controller) => _DemoCard(controller: controller),
          )
        : CardRecorder(_controller);
    final bytes = await _run(recorder.cancel, switch (format) {
      _Format.gif => recorder.recordGif(
        motion: _cardMotion,
        duration: duration,
        canvas: canvas,
        background: _background,
        // On the web, encoding runs on the main thread; dithering is the
        // slowest part.
        dither: !kIsWeb,
        onProgress: _onProgress,
      ),
      _Format.apng => recorder.recordApng(
        motion: _cardMotion,
        duration: duration,
        canvas: canvas,
        onProgress: _onProgress,
      ),
      _Format.mp4 => recorder.recordVideo(
        encoder: WebMp4VideoEncoder(),
        motion: _cardMotion,
        duration: duration,
        canvas: canvas,
        background: _background,
        onProgress: _onProgress,
      ),
    });
    if (bytes != null && mounted) await _preview(bytes, format);
  }

  Future<void> _shareGif() {
    final recording = _controller.shareGif(
      motion: _cardMotion,
      canvas: _canvas.forFormat(_Format.gif),
      background: _background,
      dither: !kIsWeb,
      sharePositionOrigin: _shareOrigin(_shareGifKey),
      onProgress: _onProgress,
    );
    return _run(recording.cancel, recording);
  }

  Future<void> _preview(Uint8List bytes, _Format format) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${format.label} · ${(bytes.length / 1024).round()} KB'),
        content: format == _Format.mp4
            ? const Text('Share or save the video to play it.')
            : Image.memory(bytes, height: 360, gaplessPlayback: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () => SharePlusHelper.shareBytes(
              bytes,
              name: format.fileName,
              mimeType: format.mimeType,
            ),
            icon: const Icon(Icons.ios_share),
            label: const Text('Share'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _progress != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Export & share')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: SizedBox.fromSize(
              size: _cardSize,
              child: _DemoCard(controller: _controller),
            ),
          ),
          const SizedBox(height: 24),
          Text('Motion', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final m in _Motion.values)
                ChoiceChip(
                  label: Text(m.name),
                  selected: m == _motion,
                  onSelected: busy ? null : (_) => setState(() => _motion = m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SegmentedButton<_Format>(
            segments: [
              for (final f in _Format.values)
                ButtonSegment(
                  value: f,
                  label: Text(f.label),
                  enabled: f != _Format.mp4 || _canRecordMp4,
                ),
            ],
            selected: {_format},
            onSelectionChanged: busy
                ? null
                : (s) => setState(() => _format = s.first),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              for (final c in _Canvas.values)
                ChoiceChip(
                  label: Text(c.label),
                  selected: c == _canvas,
                  onSelected: busy ? null : (_) => setState(() => _canvas = c),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Record off-screen'),
            subtitle: const Text('The card above stays still and usable'),
            value: _offscreen,
            onChanged: busy ? null : (v) => setState(() => _offscreen = v),
          ),
          Row(
            children: [
              const Text('Length'),
              Expanded(
                child: Slider(
                  value: _seconds,
                  min: 1,
                  max: 5,
                  divisions: 8,
                  label: '${_seconds}s',
                  onChanged: busy ? null : (v) => setState(() => _seconds = v),
                ),
              ),
              Text('${_seconds.toStringAsFixed(1)}s'),
            ],
          ),
          const SizedBox(height: 8),
          if (busy) ...[
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_progress! < 0.8 ? 'Recording…' : 'Encoding…'),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel'),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : _record,
                icon: const Icon(Icons.movie_creation_outlined),
                label: const Text('Record'),
              ),
              OutlinedButton.icon(
                key: _sharePngKey,
                onPressed: busy
                    ? null
                    : () => _controller.shareImage(
                        canvas: _canvas.forFormat(_Format.mp4),
                        sharePositionOrigin: _shareOrigin(_sharePngKey),
                      ),
                icon: const Icon(Icons.image_outlined),
                label: const Text('Share PNG'),
              ),
              OutlinedButton.icon(
                key: _shareGifKey,
                onPressed: busy ? null : _shareGif,
                icon: const Icon(Icons.gif_box_outlined),
                label: const Text('Share GIF'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shares raw bytes that were already recorded.
abstract final class SharePlusHelper {
  static Future<void> shareBytes(
    Uint8List bytes, {
    required String name,
    required String mimeType,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: name)],
        fileNameOverrides: [name],
      ),
    );
  }
}

const _cardSize = Size(240, 330);

class _DemoCard extends StatelessWidget {
  const _DemoCard({required this.controller});

  final TiltShineController controller;

  @override
  Widget build(BuildContext context) => TiltShineCard(
    controller: controller,
    shine: const ShineConfig.gold(),
    shadow: const ShadowConfig(),
    spin: const SpinConfig(),
    back: const _CardFace(back: true),
    borderRadius: BorderRadius.circular(18),
    child: const _CardFace(),
  );
}

class _CardFace extends StatelessWidget {
  const _CardFace({this.back = false});

  final bool back;

  static const _gold = Color(0xFFE6C35C);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: back
              ? const [Color(0xFF1E1A12), Color(0xFF0D0D0D)]
              : const [Color(0xFF2B2B2B), Color(0xFF0D0D0D), Color(0xFF1E1A12)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              back ? Icons.workspace_premium : Icons.emoji_events,
              size: 84,
              color: _gold,
            ),
            const SizedBox(height: 12),
            Text(
              back ? 'CERTIFIED' : 'CHAMPION',
              style: const TextStyle(
                color: _gold,
                fontSize: 22,
                letterSpacing: 6,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
