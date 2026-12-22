import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tilt_shine_card_export/share.dart';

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

enum _Motion { orbit, sway, spin, nod }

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
  CardAnimationFormat _format = CardAnimationFormat.gif;
  double _seconds = 2;
  double? _progress;

  /// The recording in progress, kept so it can be cancelled.
  CardRecording<Object?>? _recording;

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

  /// Runs [recording], showing its progress and a Cancel button.
  Future<T?> _run<T>(CardRecording<T> recording) async {
    setState(() {
      _progress = 0;
      _recording = recording;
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
          _recording = null;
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
    final bytes = await _run(
      _format == CardAnimationFormat.gif
          ? _controller.recordGif(
              motion: _cardMotion,
              duration: duration,
              background: const Color(0xFF0E1012),
              // On the web, encoding runs on the main thread; dithering is
              // the slowest part.
              dither: !kIsWeb,
              onProgress: _onProgress,
            )
          : _controller.recordApng(
              motion: _cardMotion,
              duration: duration,
              onProgress: _onProgress,
            ),
    );
    if (bytes != null && mounted) await _preview(bytes);
  }

  Future<void> _shareGif() => _run(
    _controller.shareGif(
      motion: _cardMotion,
      background: const Color(0xFF0E1012),
      dither: !kIsWeb,
      sharePositionOrigin: _shareOrigin(_shareGifKey),
      onProgress: _onProgress,
    ),
  );

  Future<void> _preview(Uint8List bytes) {
    final isGif = _format == CardAnimationFormat.gif;
    final name = isGif ? 'card.gif' : 'card.png';
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${isGif ? 'GIF' : 'Animated PNG'} · '
          '${(bytes.length / 1024).round()} KB',
        ),
        content: Image.memory(bytes, height: 360, gaplessPlayback: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () => SharePlusHelper.shareBytes(
              bytes,
              name: name,
              mimeType: isGif ? 'image/gif' : 'image/png',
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
            child: SizedBox(
              width: 240,
              height: 330,
              child: TiltShineCard(
                controller: _controller,
                shine: const ShineConfig.gold(),
                shadow: const ShadowConfig(),
                spin: const SpinConfig(),
                back: const _CardFace(back: true),
                borderRadius: BorderRadius.circular(18),
                child: const _CardFace(),
              ),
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
          SegmentedButton<CardAnimationFormat>(
            segments: const [
              ButtonSegment(value: CardAnimationFormat.gif, label: Text('GIF')),
              ButtonSegment(
                value: CardAnimationFormat.apng,
                label: Text('Animated PNG'),
              ),
            ],
            selected: {_format},
            onSelectionChanged: busy
                ? null
                : (s) => setState(() => _format = s.first),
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
                  onPressed: _recording?.cancel,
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
