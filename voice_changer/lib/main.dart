import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'eleven_labs.dart';
import 'media_tools.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await Settings.load();
  runApp(VoiceChangerApp(settings: settings));
}

class VoiceChangerApp extends StatelessWidget {
  const VoiceChangerApp({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مغيّر الصوت',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: HomeScreen(settings: settings),
    );
  }
}

enum _Step { idle, extracting, converting, merging, done }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.settings});

  final Settings settings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TextEditingController _keyController =
      TextEditingController(text: widget.settings.apiKey);

  Settings get _settings => widget.settings;

  String? _videoPath;
  String? _resultPath;
  VideoPlayerController? _player;
  _Step _step = _Step.idle;
  bool _saved = false;

  bool get _busy =>
      _step == _Step.extracting ||
      _step == _Step.converting ||
      _step == _Step.merging;

  bool get _ready =>
      _settings.apiKey.isNotEmpty &&
      _settings.voiceId != null &&
      _videoPath != null &&
      !_busy;

  @override
  void dispose() {
    _keyController.dispose();
    _player?.dispose();
    super.dispose();
  }

  ElevenLabsClient _client() => ElevenLabsClient(apiKey: _settings.apiKey);

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade800),
    );
  }

  String _describe(Object error) {
    if (error is ElevenLabsException) return error.message;
    if (error is MediaException) return error.message;
    if (error is SocketException) return 'ما فيه اتصال بالإنترنت.';
    return 'صار خطأ: $error';
  }

  Future<void> _setPlayer(String? path) async {
    final old = _player;
    _player = null;
    await old?.dispose();
    if (path == null) return;
    final player = VideoPlayerController.file(File(path));
    await player.initialize();
    await player.setLooping(true);
    if (!mounted) {
      await player.dispose();
      return;
    }
    setState(() => _player = player);
  }

  // ---------------------------------------------------------------- voices

  Future<void> _chooseVoice() async {
    if (_settings.apiKey.isEmpty) {
      _showError('اكتب مفتاح API أول.');
      return;
    }
    final client = _client();
    try {
      final voices = await client.listVoices();
      if (!mounted) return;
      final chosen = await showModalBottomSheet<Voice>(
        context: context,
        showDragHandle: true,
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final v in voices)
                ListTile(
                  leading: Icon(v.isCloned ? Icons.person : Icons.record_voice_over),
                  title: Text(v.name),
                  subtitle: Text(v.isCloned ? 'صوت مستنسخ' : 'صوت جاهز من ElevenLabs'),
                  selected: v.id == _settings.voiceId,
                  onTap: () => Navigator.pop(context, v),
                ),
            ],
          ),
        ),
      );
      if (chosen != null) setState(() => _settings.setVoice(chosen.id, chosen.name));
    } catch (e) {
      _showError(_describe(e));
    } finally {
      client.close();
    }
  }

  Future<void> _addVoice() async {
    if (_settings.apiKey.isEmpty) {
      _showError('اكتب مفتاح API أول.');
      return;
    }
    final result = await showDialog<(String, List<PlatformFile>)>(
      context: context,
      builder: (context) => const _AddVoiceDialog(),
    );
    if (result == null) return;
    final (name, files) = result;

    final client = _client();
    try {
      _showProgressDialog('جاري استنساخ الصوت…');
      final samples = [
        for (final f in files)
          (filename: f.name, bytes: await File(f.path!).readAsBytes()),
      ];
      final id = await client.addVoice(name: name, samples: samples);
      if (!mounted) return;
      Navigator.of(context).pop();
      setState(() => _settings.setVoice(id, name));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم! صوت "$name" جاهز.')),
      );
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      _showError(_describe(e));
    } finally {
      client.close();
    }
  }

  void _showProgressDialog(String text) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- video

  Future<void> _pickVideo(ImageSource source) async {
    final file = await ImagePicker().pickVideo(source: source);
    if (file == null) return;
    setState(() {
      _videoPath = file.path;
      _resultPath = null;
      _step = _Step.idle;
      _saved = false;
    });
    await _setPlayer(file.path);
  }

  Future<void> _convert() async {
    final video = _videoPath;
    final voiceId = _settings.voiceId;
    if (video == null || voiceId == null) return;

    final client = _client();
    try {
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final original = '${dir.path}/original_$stamp.mp3';
      final newVoice = '${dir.path}/voice_$stamp.mp3';
      final out = '${dir.path}/changed_$stamp.mp4';

      setState(() => _step = _Step.extracting);
      await MediaTools.extractAudio(video, original);

      setState(() => _step = _Step.converting);
      final converted = await client.speechToSpeech(
        voiceId: voiceId,
        audio: await File(original).readAsBytes(),
      );
      await File(newVoice).writeAsBytes(converted);

      setState(() => _step = _Step.merging);
      await MediaTools.replaceAudio(video, newVoice, out);

      setState(() {
        _resultPath = out;
        _step = _Step.done;
        _saved = false;
      });
      await _setPlayer(out);
      await _player?.play();
    } catch (e) {
      setState(() => _step = _Step.idle);
      _showError(_describe(e));
    } finally {
      client.close();
    }
  }

  Future<void> _save() async {
    final path = _resultPath;
    if (path == null) return;
    try {
      await Gal.putVideo(path);
      setState(() => _saved = true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('انحفظ الفيديو في معرض الصور ✅')),
      );
    } catch (e) {
      _showError('ما قدرت أحفظ الفيديو: $e');
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مغيّر الصوت 🎙️')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section(
            number: 1,
            title: 'الإعدادات',
            children: [
              TextField(
                key: const ValueKey('api-key'),
                controller: _keyController,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'مفتاح API من ElevenLabs',
                  helperText: 'من موقع elevenlabs.io: الإعدادات ← API Keys',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _settings.apiKey = v),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.record_voice_over),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _settings.voiceName == null
                          ? 'ما اخترت صوت بعد'
                          : 'الصوت: ${_settings.voiceName}',
                      key: const ValueKey('voice-name'),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _chooseVoice,
                    icon: const Icon(Icons.list),
                    label: const Text('اختر صوت من حسابك'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _addVoice,
                    icon: const Icon(Icons.add),
                    label: const Text('استنسخ صوت جديد'),
                  ),
                ],
              ),
            ],
          ),
          _section(
            number: 2,
            title: 'الفيديو',
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _pickVideo(ImageSource.gallery),
                    icon: const Icon(Icons.video_library),
                    label: const Text('اختر من المعرض'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _pickVideo(ImageSource.camera),
                    icon: const Icon(Icons.videocam),
                    label: const Text('صوّر فيديو'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'الأفضل فيديو أقل من ٥ دقائق، وتتكلم فيه بوضوح.',
                style: TextStyle(color: Colors.white60),
              ),
              if (_player != null && _player!.value.isInitialized) ...[
                const SizedBox(height: 12),
                _VideoView(controller: _player!),
              ],
            ],
          ),
          _section(
            number: 3,
            title: 'غيّر الصوت',
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('convert'),
                  onPressed: _ready ? _convert : null,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('غيّر صوتي', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
              if (!_ready && !_busy && _step != _Step.done)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _missingText(),
                    style: const TextStyle(color: Colors.white60),
                  ),
                ),
              if (_busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(switch (_step) {
                  _Step.extracting => 'أطلّع الصوت من الفيديو… (١ من ٣)',
                  _Step.converting => 'أحوّل صوتك عند ElevenLabs… (٢ من ٣)',
                  _ => 'أركّب الصوت الجديد على الفيديو… (٣ من ٣)',
                }),
              ],
              if (_step == _Step.done) ...[
                const SizedBox(height: 12),
                const Text(
                  'خلصت! شغّل الفيديو فوق واسمع الصوت الجديد.',
                  style: TextStyle(color: Colors.greenAccent, fontSize: 16),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _saved ? null : _save,
                  icon: Icon(_saved ? Icons.check : Icons.download),
                  label: Text(_saved ? 'محفوظ' : 'احفظ في الجوال'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _missingText() {
    if (_settings.apiKey.isEmpty) return 'اكتب مفتاح API في الخطوة ١.';
    if (_settings.voiceId == null) return 'اختر أو استنسخ الصوت في الخطوة ١.';
    return 'اختر فيديو في الخطوة ٢.';
  }

  Widget _section({
    required int number,
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 14, child: Text('$number')),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _VideoView extends StatefulWidget {
  const _VideoView({required this.controller});

  final VideoPlayerController controller;

  @override
  State<_VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<_VideoView> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChange);
  }

  @override
  void didUpdateWidget(_VideoView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onChange);
      widget.controller.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio,
        child: GestureDetector(
          onTap: () {
            if (c.value.isPlaying) {
              c.pause();
            } else {
              c.play();
            }
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(c),
              if (!c.value.isPlaying)
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.play_arrow, size: 40, color: Colors.white),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for the voice's name and recordings, and for confirmation that the
/// person agrees to having their voice cloned.
class _AddVoiceDialog extends StatefulWidget {
  const _AddVoiceDialog();

  @override
  State<_AddVoiceDialog> createState() => _AddVoiceDialogState();
}

class _AddVoiceDialogState extends State<_AddVoiceDialog> {
  final _name = TextEditingController(text: 'خالي');
  List<PlatformFile> _files = [];
  bool _consent = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isNotEmpty) {
      setState(() => _files = files.where((f) => f.path != null).toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _name.text.trim().isNotEmpty && _files.isNotEmpty && _consent;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('استنسخ صوت جديد'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'اسم الصوت'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              const Text(
                'اختر تسجيلات لصاحب الصوت وهو يتكلم بوضوح، مجموعها من دقيقة '
                'إلى ٥ دقائق، بدون موسيقى أو ضجة.',
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.audio_file),
                label: Text(
                  _files.isEmpty ? 'اختر التسجيلات' : 'تم اختيار ${_files.length} ملف',
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'صاحب هذا الصوت عارف وموافق إن صوته يُستنسخ ويُستخدم في الفيديوهات',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: canSave
                ? () => Navigator.pop(context, (_name.text.trim(), _files))
                : null,
            child: const Text('استنسخ'),
          ),
        ],
      ),
    );
  }
}
