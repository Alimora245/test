import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import 'effects.dart';
import 'free_voice.dart';
import 'history.dart';
import 'l10n.dart';
import 'media_tools.dart';
import 'settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await Settings.load();
  runApp(VoiceChangerApp(settings: settings));
}

class VoiceChangerApp extends StatefulWidget {
  const VoiceChangerApp({super.key, required this.settings});

  final Settings settings;

  @override
  State<VoiceChangerApp> createState() => _VoiceChangerAppState();
}

class _VoiceChangerAppState extends State<VoiceChangerApp> {
  Settings get _settings => widget.settings;

  void _setTheme(ThemeMode mode) => setState(() => _settings.themeMode = mode);

  void _setLanguage(String? code) => setState(() => _settings.languageCode = code);

  void _setSeenIntro(bool seen) => setState(() => _settings.seenIntro = seen);

  @override
  Widget build(BuildContext context) {
    final code = _settings.languageCode;
    return MaterialApp(
      onGenerateTitle: (context) => S.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _settings.themeMode,
      locale: code == null ? null : Locale(code),
      supportedLocales: S.supported,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Arabic devices get Arabic; everything else gets English.
      // The device language if the app has it, otherwise English.
      localeResolutionCallback: (device, _) => S.resolve(device),
      home: _settings.seenIntro
          ? HomeScreen(
              settings: _settings,
              onThemeChanged: _setTheme,
              onLanguageChanged: _setLanguage,
              onShowIntro: () => _setSeenIntro(false),
            )
          : IntroScreen(onDone: () => _setSeenIntro(true)),
    );
  }
}

enum _Step { idle, extracting, converting, merging, applying, done }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    required this.onShowIntro,
  });

  final Settings settings;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<String?> onLanguageChanged;
  final VoidCallback onShowIntro;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TextEditingController _spaceController =
      TextEditingController(text: widget.settings.spaceUrl);
  late final TextEditingController _tokenController =
      TextEditingController(text: widget.settings.hfToken);

  Settings get _settings => widget.settings;
  late final History _history = History(_settings);

  String? _videoPath;
  String? _resultPath;
  VideoPlayerController? _player;
  _Step _step = _Step.idle;
  bool _saved = false;

  /// Which one the player shows once there is a result: the new voice or
  /// the original.
  bool _showingNew = true;

  bool get _busy =>
      _step == _Step.extracting ||
      _step == _Step.converting ||
      _step == _Step.merging ||
      _step == _Step.applying;

  bool get _aiMode => _settings.aiMode;

  VoiceEffect? get _effect => VoiceEffect.byName(_settings.effect);

  bool get _voiceReady =>
      _aiMode ? _settings.referencePath != null && _settings.consent : _effect != null;

  bool get _ready => _voiceReady && _videoPath != null && !_busy;

  @override
  void dispose() {
    _spaceController.dispose();
    _tokenController.dispose();
    _player?.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  String _describe(Object error) {
    final s = S.of(context);
    if (error is FreeVoiceException) return s.freeVoiceError(error.error);
    if (error is MediaException) return s.mediaError(error.error);
    if (error is SocketException) return s.noInternet;
    return s.unknownError(error);
  }

  Future<void> _setPlayer(String? path) async {
    final old = _player;
    setState(() => _player = null);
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

  // ----------------------------------------------------------------- input

  Future<void> _pickVideo(ImageSource source) async {
    final file = await ImagePicker().pickVideo(source: source);
    if (file == null) return;
    setState(() {
      _videoPath = file.path;
      _resultPath = null;
      _step = _Step.idle;
      _saved = false;
      _showingNew = true;
    });
    await _setPlayer(file.path);
  }

  Future<void> _pickReference() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty || files.first.path == null) return;
    final picked = files.first;
    final dir = await getApplicationDocumentsDirectory();
    final dot = picked.name.lastIndexOf('.');
    final ext = dot == -1 ? 'mp3' : picked.name.substring(dot + 1);
    final saved = '${dir.path}/reference_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await File(picked.path!).copy(saved);
    setState(() => _settings.setReference(saved, picked.name));
  }

  Future<void> _startOver() async {
    setState(() {
      _videoPath = null;
      _resultPath = null;
      _step = _Step.idle;
      _saved = false;
    });
    await _setPlayer(null);
  }

  // --------------------------------------------------------------- convert

  /// Turns [speech] (MP3 bytes) into the chosen voice.
  Future<ConvertedAudio> _changeVoice(Uint8List speech) async {
    final client = FreeVoiceClient(
      spaceUrl: _settings.spaceUrl.isEmpty ? null : _settings.spaceUrl,
      token: _settings.hfToken,
    );
    try {
      final reference = _settings.referencePath!;
      return await client.convert(
        source: speech,
        sourceName: 'speech.mp3',
        reference: await File(reference).readAsBytes(),
        referenceName: reference.split('/').last,
      );
    } finally {
      client.close();
    }
  }

  Future<void> _convert() async {
    final video = _videoPath;
    if (video == null || !_voiceReady) return;
    final denoise = _settings.denoise;

    try {
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final out = '${dir.path}/changed_$stamp.mp4';
      final String label;

      if (_aiMode) {
        label = 'ai';
        final original = '${dir.path}/original_$stamp.mp3';
        setState(() => _step = _Step.extracting);
        await MediaTools.extractAudio(video, original, denoise: denoise);

        setState(() => _step = _Step.converting);
        final converted = await _changeVoice(await File(original).readAsBytes());
        final newVoice = '${dir.path}/voice_$stamp.${converted.extension}';
        await File(newVoice).writeAsBytes(converted.bytes);

        setState(() => _step = _Step.merging);
        await MediaTools.replaceAudio(video, newVoice, out);
      } else {
        final effect = _effect!;
        label = effect.name;
        setState(() => _step = _Step.applying);
        await Effects.apply(video, out, effect, denoise: denoise);
      }

      setState(() {
        _resultPath = out;
        _step = _Step.done;
        _saved = false;
        _showingNew = true;
      });
      await _setPlayer(out);
      await _player?.play();
      await _afterSuccess(out, label);
    } catch (e) {
      if (!mounted) return;
      setState(() => _step = _Step.idle);
      _showError(_describe(e));
    }
  }

  /// Keeps the video in "My videos" and, after a couple of good results,
  /// asks once for a rating.
  Future<void> _afterSuccess(String out, String label) async {
    try {
      await _history.add(out, label);
    } catch (_) {
      // "My videos" is a convenience; the result is still on screen.
    }
    final count = _settings.successCount + 1;
    _settings.successCount = count;
    if (count == 2) {
      try {
        final review = InAppReview.instance;
        if (await review.isAvailable()) await review.requestReview();
      } catch (_) {}
    }
  }

  Future<void> _share() async {
    final path = _resultPath;
    if (path == null) return;
    await shareVideo(path);
  }

  Future<void> _compare(bool showNew) async {
    if (showNew == _showingNew) return;
    setState(() => _showingNew = showNew);
    await _setPlayer(showNew ? _resultPath : _videoPath);
    await _player?.play();
  }

  void _openHistory() {
    _player?.pause();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => HistoryScreen(history: _history)),
    );
  }

  Future<void> _save() async {
    final path = _resultPath;
    if (path == null) return;
    final s = S.of(context);
    try {
      await Gal.putVideo(path);
      setState(() => _saved = true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.savedMessage)));
    } catch (e) {
      _showError('${s.saveFailed}: $e');
    }
  }

  // -------------------------------------------------------------- settings

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _SettingsSheet(
        settings: _settings,
        onThemeChanged: widget.onThemeChanged,
        onLanguageChanged: widget.onLanguageChanged,
        onShowIntro: widget.onShowIntro,
      ),
    );
  }

  // -------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: _Backdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              _Header(
                active: _busy,
                onSettings: _openSettings,
                onHistory: _openHistory,
                onToggleTheme: () =>
                    widget.onThemeChanged(dark ? ThemeMode.light : ThemeMode.dark),
                onPickLanguage: () => showLanguagePicker(
                  context,
                  current: _settings.languageCode,
                  onChanged: widget.onLanguageChanged,
                ),
              ),
              const SizedBox(height: 20),
              _StepCard(
                number: 1,
                title: s.stepVoice,
                icon: Icons.record_voice_over_rounded,
                done: _voiceReady,
                children: _voiceStep(s),
              ),
              _StepCard(
                number: 2,
                title: s.stepVideo,
                icon: Icons.movie_creation_rounded,
                done: _videoPath != null,
                children: _videoStep(s),
              ),
              _StepCard(
                number: 3,
                title: s.stepConvert,
                icon: Icons.auto_awesome_rounded,
                done: _step == _Step.done,
                children: _convertStep(s),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _voiceStep(S s) {
    return [
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          key: const ValueKey('mode'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.auto_fix_high_rounded),
              label: Text(s.modeEffects, key: const ValueKey('mode-fx'), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.psychology_rounded),
              label: Text(s.modeAi, key: const ValueKey('mode-ai'), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
            ),
          ],
          selected: {_aiMode},
          onSelectionChanged:
              _busy ? null : (v) => setState(() => _settings.aiMode = v.first),
        ),
      ),
      const SizedBox(height: 14),
      ...(_aiMode ? _aiVoice(s) : _effectsList(s)),
    ];
  }

  List<Widget> _effectsList(S s) {
    final scheme = Theme.of(context).colorScheme;
    final chosen = _effect;
    return [
      Text(s.effectsHelp, style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5)),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.05,
        children: [
          for (final e in VoiceEffect.values)
            _EffectTile(
              key: ValueKey('fx-${e.name}'),
              effect: e,
              label: s.effectName(e),
              selected: e == chosen,
              onTap: _busy ? null : () => setState(() => _settings.effect = e.name),
            ),
        ],
      ),
    ];
  }

  List<Widget> _aiVoice(S s) {
    final scheme = Theme.of(context).colorScheme;
    final name = _settings.referenceName;
    return [
      Text(s.voiceHelp, style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5)),
      const SizedBox(height: 14),
      _Tile(
        child: Row(
          children: [
            _GradientIcon(
              icon: name == null ? Icons.mic_none_rounded : Icons.graphic_eq_rounded,
              colors: const [AppColors.aqua, AppColors.violet],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name ?? s.noSample,
                key: const ValueKey('reference-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: name == null ? FontWeight.normal : FontWeight.w600,
                  color: name == null ? scheme.onSurfaceVariant : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: _busy ? null : _pickReference,
          icon: const Icon(Icons.library_music_rounded),
          label: Text(name == null ? s.pickSample : s.changeSample),
        ),
      ),
      const SizedBox(height: 6),
      SwitchListTile(
        key: const ValueKey('consent'),
        value: _settings.consent,
        onChanged: _busy ? null : (v) => setState(() => _settings.consent = v),
        contentPadding: EdgeInsets.zero,
        title: Text(s.consent, style: const TextStyle(fontSize: 14)),
      ),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: Icon(Icons.tune_rounded, color: scheme.primary),
          title: Text(s.advanced, style: const TextStyle(fontSize: 14)),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            TextField(
              controller: _tokenController,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: s.hfToken,
                helperText: s.hfTokenHelp,
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.key_rounded),
              ),
              onChanged: (v) => _settings.hfToken = v,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _spaceController,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: s.serviceUrl,
                hintText: FreeVoiceClient.defaultSpaceUrl,
                helperText: s.serviceUrlHelp,
                prefixIcon: const Icon(Icons.link_rounded),
              ),
              onChanged: (v) => _settings.spaceUrl = v,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _videoStep(S s) {
    final scheme = Theme.of(context).colorScheme;
    final player = _player;
    return [
      Row(
        children: [
          Expanded(
            child: _BigOption(
              icon: Icons.photo_library_rounded,
              label: s.fromGallery,
              colors: const [AppColors.violet, AppColors.pink],
              onTap: _busy ? null : () => _pickVideo(ImageSource.gallery),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _BigOption(
              icon: Icons.videocam_rounded,
              label: s.recordVideo,
              colors: const [AppColors.pink, AppColors.amber],
              onTap: _busy ? null : () => _pickVideo(ImageSource.camera),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Icon(Icons.lightbulb_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(s.videoHelp,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
          ),
        ],
      ),
      if (player != null && player.value.isInitialized) ...[
        const SizedBox(height: 14),
        _VideoView(controller: player),
      ],
      if (_resultPath != null && !_busy) ...[
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            key: const ValueKey('compare'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.history_rounded),
                label: Text(s.compareOriginal, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(s.compareNew, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              ),
            ],
            selected: {_showingNew},
            onSelectionChanged: (v) => _compare(v.first),
          ),
        ),
      ],
    ];
  }

  String _missingText(S s) {
    if (!_aiMode) return _effect == null ? s.needEffect : s.needVideo;
    if (_settings.referencePath == null) return s.needSample;
    if (!_settings.consent) return s.needConsent;
    return s.needVideo;
  }

  List<Widget> _convertStep(S s) {
    final scheme = Theme.of(context).colorScheme;
    final stepIndex = switch (_step) {
      _Step.extracting => 1,
      _Step.converting => 2,
      _ => 3,
    };
    return [
      SwitchListTile(
        key: const ValueKey('denoise'),
        value: _settings.denoise,
        onChanged: _busy ? null : (v) => setState(() => _settings.denoise = v),
        contentPadding: EdgeInsets.zero,
        secondary: Icon(Icons.noise_aware_rounded, color: scheme.primary),
        title: Text(s.denoise, style: const TextStyle(fontSize: 14)),
      ),
      const SizedBox(height: 6),
      GlowButton(
        key: const ValueKey('convert'),
        onPressed: _ready ? _convert : null,
        icon: Icons.auto_awesome_rounded,
        label: s.convert,
      ),
      if (!_ready && !_busy && _step != _Step.done)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _missingText(s),
                  key: const ValueKey('missing'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      if (_step == _Step.applying) ...[
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: const LinearProgressIndicator(minHeight: 6),
        ),
        const SizedBox(height: 12),
        Text(s.applyingEffect,
            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700)),
      ],
      if (_busy && _step != _Step.applying) ...[
        const SizedBox(height: 18),
        Row(
          children: [
            for (var i = 1; i <= 3; i++) ...[
              if (i > 1) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    gradient: i <= stepIndex ? AppColors.brandGradient : null,
                    color: i <= stepIndex ? null : scheme.outlineVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Text(s.stepOf(stepIndex),
            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(switch (_step) {
          _Step.extracting => s.extracting,
          _Step.converting => s.converting,
          _ => s.merging,
        }),
      ],
      if (_step == _Step.done) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.aqua.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.celebration_rounded, color: AppColors.aqua),
              const SizedBox(width: 10),
              Expanded(child: Text(s.done, style: const TextStyle(fontWeight: FontWeight.w600))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _saved ? null : _save,
                icon: Icon(_saved ? Icons.check_rounded : Icons.download_rounded),
                label: Text(_saved ? s.saved : s.save),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonalIcon(
                key: const ValueKey('share'),
                onPressed: _share,
                icon: const Icon(Icons.share_rounded),
                label: Text(s.share),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _startOver,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(s.newVideo),
        ),
      ],
    ];
  }
}

// ------------------------------------------------------------------ widgets

/// Gradient page background with soft coloured glows.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    final glow = b == Brightness.dark ? 0.35 : 0.22;
    Widget blob(Color c, double size) => IgnorePointer(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [c.withValues(alpha: glow), c.withValues(alpha: 0)],
              ),
            ),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: AppColors.background(b),
        ),
      ),
      child: Stack(
        children: [
          PositionedDirectional(top: -120, start: -100, child: blob(AppColors.violet, 360)),
          PositionedDirectional(top: 220, end: -140, child: blob(AppColors.pink, 340)),
          PositionedDirectional(bottom: -120, start: -60, child: blob(AppColors.aqua, 320)),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.active,
    required this.onSettings,
    required this.onHistory,
    required this.onToggleTheme,
    required this.onPickLanguage,
  });

  final bool active;
  final VoidCallback onSettings;
  final VoidCallback onHistory;
  final VoidCallback onToggleTheme;
  final VoidCallback onPickLanguage;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.violet.withValues(alpha: 0.4),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.mic_rounded, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ShaderMask(
                shaderCallback: (r) => AppColors.brandGradient
                    .createShader(r, textDirection: Directionality.of(context)),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    s.appTitle,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            _RoundIconButton(
              key: const ValueKey('history-button'),
              tooltip: s.history,
              onPressed: onHistory,
              child: Icon(Icons.video_library_rounded, color: scheme.primary, size: 20),
            ),
            const SizedBox(width: 6),
            _RoundIconButton(
              key: const ValueKey('language-button'),
              tooltip: s.language,
              onPressed: onPickLanguage,
              child: Icon(Icons.translate_rounded, color: scheme.primary, size: 20),
            ),
            const SizedBox(width: 6),
            _RoundIconButton(
              key: const ValueKey('theme-toggle'),
              tooltip: s.theme,
              onPressed: onToggleTheme,
              child: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  color: scheme.primary, size: 20),
            ),
            const SizedBox(width: 6),
            _RoundIconButton(
              key: const ValueKey('settings'),
              tooltip: s.settings,
              onPressed: onSettings,
              child: Icon(Icons.settings_rounded, color: scheme.primary, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(s.tagline, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15)),
        const SizedBox(height: 14),
        SizedBox(height: 56, child: _Waveform(active: active)),
      ],
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    super.key,
    required this.child,
    required this.onPressed,
    required this.tooltip,
  });

  final Widget child;
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.surface.withValues(alpha: 0.7),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(width: 40, height: 40, child: Center(child: child)),
        ),
      ),
    );
  }
}

/// Animated sound bars under the title; they jump higher while converting.
class _Waveform extends StatefulWidget {
  const _Waveform({required this.active});

  final bool active;

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: _WavePainter(_controller.value, widget.active ? 1.0 : 0.45),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.t, this.energy);

  final double t;
  final double energy;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 40;
    final gap = size.width / bars;
    final barWidth = gap * 0.55;
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [AppColors.aqua, AppColors.violet, AppColors.pink],
      ).createShader(Offset.zero & size)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;
    final phase = t * 2 * math.pi;
    for (var i = 0; i < bars; i++) {
      final x = gap * (i + 0.5);
      final wave = math.sin(phase * 2 + i * 0.45) * 0.5 +
          math.sin(phase * 3 - i * 0.23) * 0.3 +
          math.sin(phase + i * 0.9) * 0.2;
      final h = size.height * (0.12 + energy * 0.44 * (wave.abs() + 0.15));
      final mid = size.height / 2;
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.t != t || old.energy != energy;
}

/// Frosted card for one step.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.icon,
    required this.done,
    required this.children,
  });

  final int number;
  final String title;
  final IconData icon;
  final bool done;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(28);
    // The shadow sits on a plain box; the card itself is a Material so the
    // switch and expansion rows inside can show their ink.
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.violet.withValues(alpha: dark ? 0.18 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: scheme.surface.withValues(alpha: dark ? 0.72 : 0.85),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: done
                ? AppColors.aqua.withValues(alpha: 0.6)
                : (dark ? Colors.white : AppColors.violet).withValues(alpha: 0.08),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: done
                      ? const LinearGradient(colors: [AppColors.aqua, Color(0xFF14B8A6)])
                      : AppColors.brandGradient,
                ),
                child: Center(
                  child: done
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                      : Text(
                          '$number',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
              ),
              Icon(icon, color: scheme.primary.withValues(alpha: 0.7)),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}

class _GradientIcon extends StatelessWidget {
  const _GradientIcon({required this.icon, required this.colors});

  final IconData icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors),
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }
}

/// Large square choice, used for "gallery" and "record".
class _BigOption extends StatelessWidget {
  const _BigOption({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(colors: colors),
                    boxShadow: [
                      BoxShadow(
                        color: colors.first.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 10),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The big gradient "change my voice" button.
class GlowButton extends StatelessWidget {
  const GlowButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final scheme = Theme.of(context).colorScheme;
    final faded = scheme.onSurface.withValues(alpha: 0.4);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: enabled
            ? const LinearGradient(colors: [AppColors.violet, AppColors.pink, AppColors.amber])
            : null,
        color: enabled ? null : scheme.onSurface.withValues(alpha: 0.10),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: AppColors.pink.withValues(alpha: 0.45),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: enabled ? Colors.white : faded),
                const SizedBox(width: 10),
                // Shrinks a long label (e.g. English on a narrow phone) to fit.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: enabled ? Colors.white : faded,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({
    required this.settings,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    required this.onShowIntro,
  });

  final Settings settings;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<String?> onLanguageChanged;
  final VoidCallback onShowIntro;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final settings = widget.settings;
    const label = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    final scheme = Theme.of(context).colorScheme;
    Widget option(String key, IconData icon, String title, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            color: scheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(18),
            child: ListTile(
              key: ValueKey(key),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              leading: Icon(icon),
              title: Text(title),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onTap,
            ),
          ),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.settings, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            Text(s.theme, style: label),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text(s.themeSystem),
                    icon: const Icon(Icons.brightness_auto_rounded),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text(s.themeLight),
                    icon: const Icon(Icons.light_mode_rounded),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text(s.themeDark),
                    icon: const Icon(Icons.dark_mode_rounded),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (v) {
                  widget.onThemeChanged(v.first);
                  setState(() {});
                },
              ),
            ),
            const SizedBox(height: 20),
            Text(s.language, style: label),
            const SizedBox(height: 10),
            Material(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                key: const ValueKey('settings-language'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                leading: const Icon(Icons.translate_rounded),
                title: Text(
                  settings.languageCode == null
                      ? '${s.languageSystem} · ${s.languageName}'
                      : s.languageName,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLanguagePicker(
                  context,
                  current: settings.languageCode,
                  onChanged: (code) {
                    widget.onLanguageChanged(code);
                    setState(() {});
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            option('privacy', Icons.shield_outlined, s.privacy, () {
              showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  icon: const Icon(Icons.shield_rounded),
                  title: Text(s.privacy),
                  content: SingleChildScrollView(
                    child: Text(s.privacyText, key: const ValueKey('privacy-text')),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(MaterialLocalizations.of(context).okButtonLabel),
                    ),
                  ],
                ),
              );
            }),
            option('rate', Icons.star_rate_rounded, s.rateApp, () {
              InAppReview.instance.openStoreListing().catchError((_) {});
            }),
            option('show-intro', Icons.slideshow_rounded, s.showIntro, () {
              Navigator.pop(context);
              widget.onShowIntro();
            }),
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
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: AspectRatio(
          aspectRatio: c.value.aspectRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: GestureDetector(
              onTap: () => c.value.isPlaying ? c.pause() : c.play(),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(c),
                  AnimatedOpacity(
                    opacity: c.value.isPlaying ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.brandGradient,
                      ),
                      child: const Icon(Icons.play_arrow_rounded, size: 40, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet listing every language, with a search box. [current] is the
/// chosen language code, or null for the device language.
Future<void> showLanguagePicker(
  BuildContext context, {
  required String? current,
  required ValueChanged<String?> onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _LanguagePicker(current: current, onChanged: onChanged),
  );
}

class _LanguagePicker extends StatefulWidget {
  const _LanguagePicker({required this.current, required this.onChanged});

  final String? current;
  final ValueChanged<String?> onChanged;

  @override
  State<_LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<_LanguagePicker> {
  String _query = '';

  void _pick(String? code) {
    widget.onChanged(code);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final entries = languageNames.entries
        .where((e) => q.isEmpty || e.value.toLowerCase().contains(q) || e.key.startsWith(q))
        .toList();
    final deviceCode =
        S.resolve(WidgetsBinding.instance.platformDispatcher.locale).languageCode;
    Widget tile(String? code, String title, {String? subtitle}) {
      final selected = widget.current == code;
      return ListTile(
        key: ValueKey('lang-${code ?? 'system'}'),
        title: Text(title, style: TextStyle(fontWeight: selected ? FontWeight.w700 : null)),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: selected ? Icon(Icons.check_circle_rounded, color: scheme.primary) : null,
        onTap: () => _pick(code),
      );
    }

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const ValueKey('language-search'),
                decoration: InputDecoration(
                  hintText: s.searchLanguage,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (q.isEmpty)
                    tile(null, s.languageSystem, subtitle: languageNames[deviceCode]),
                  for (final e in entries) tile(e.key, e.value),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the phone's share sheet for a video.
Future<void> shareVideo(String path) =>
    SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'video/mp4')]));

IconData effectIcon(VoiceEffect e) => switch (e) {
      VoiceEffect.robot => Icons.smart_toy_rounded,
      VoiceEffect.chipmunk => Icons.pets_rounded,
      VoiceEffect.monster => Icons.whatshot_rounded,
      VoiceEffect.echo => Icons.landscape_rounded,
      VoiceEffect.radio => Icons.radio_rounded,
      VoiceEffect.underwater => Icons.water_rounded,
      VoiceEffect.alien => Icons.rocket_launch_rounded,
      VoiceEffect.stadium => Icons.stadium_rounded,
      VoiceEffect.reverse => Icons.fast_rewind_rounded,
    };

/// One choice in the grid of effects.
class _EffectTile extends StatelessWidget {
  const _EffectTile({
    super.key,
    required this.effect,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final VoiceEffect effect;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  static const _palette = [
    [AppColors.violet, AppColors.pink],
    [AppColors.aqua, AppColors.violet],
    [AppColors.pink, AppColors.amber],
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = _palette[effect.index % _palette.length];
    final radius = BorderRadius.circular(20);
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: selected ? LinearGradient(colors: colors) : null,
          color: selected ? null : scheme.primary.withValues(alpha: 0.08),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.first.withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? Colors.white.withValues(alpha: 0.25) : null,
                      gradient: selected ? null : LinearGradient(colors: colors),
                    ),
                    child: Icon(effectIcon(effect), color: Colors.white, size: 22),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: selected ? Colors.white : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- my videos

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.history});

  final History history;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late List<HistoryItem> _items = widget.history.items;

  Future<void> _delete(HistoryItem item) async {
    await widget.history.remove(item);
    setState(() => _items = widget.history.items);
  }

  void _play(HistoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _HistoryPlayer(path: item.path),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.history, style: const TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Colors.transparent,
      ),
      extendBodyBehindAppBar: true,
      body: _Backdrop(
        child: SafeArea(
          child: _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _GradientIcon(
                          icon: Icons.video_library_rounded,
                          colors: [AppColors.violet, AppColors.pink],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.historyEmpty,
                          key: const ValueKey('history-empty'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final item = _items[i];
                    final effect = VoiceEffect.byName(item.label);
                    final when = '${loc.formatMediumDate(item.created)} · '
                        '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(item.created))}';
                    return Material(
                      color: scheme.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(22),
                      child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                        contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                        leading: _GradientIcon(
                          icon: effect == null ? Icons.psychology_rounded : effectIcon(effect),
                          colors: const [AppColors.violet, AppColors.pink],
                        ),
                        title: Text(
                          effect == null ? s.modeAi : s.effectName(effect),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(when),
                        onTap: () => _play(item),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: s.share,
                              icon: const Icon(Icons.share_rounded),
                              onPressed: () => shareVideo(item.path),
                            ),
                            IconButton(
                              tooltip: s.deleteLabel,
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () => _delete(item),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _HistoryPlayer extends StatefulWidget {
  const _HistoryPlayer({required this.path});

  final String path;

  @override
  State<_HistoryPlayer> createState() => _HistoryPlayerState();
}

class _HistoryPlayerState extends State<_HistoryPlayer> {
  late final VideoPlayerController _player = VideoPlayerController.file(File(widget.path));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _player.initialize().then((_) async {
      await _player.setLooping(true);
      await _player.play();
      if (mounted) setState(() => _ready = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Gal.putVideo(widget.path);
      messenger.showSnackBar(SnackBar(content: Text(s.savedMessage)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${s.saveFailed}: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_ready)
              _VideoView(controller: _player)
            else
              const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(s.save),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => shareVideo(widget.path),
                    icon: const Icon(Icons.share_rounded),
                    label: Text(s.share),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- intro

/// Three short pages shown on first launch.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == 2) {
      widget.onDone();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final pages = [
      (Icons.graphic_eq_rounded, s.intro1Title, s.intro1Text, const [AppColors.violet, AppColors.pink]),
      (Icons.auto_fix_high_rounded, s.intro2Title, s.intro2Text, const [AppColors.aqua, AppColors.violet]),
      (Icons.verified_user_rounded, s.intro3Title, s.intro3Text, const [AppColors.pink, AppColors.amber]),
    ];
    return Scaffold(
      body: _Backdrop(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextButton(
                    key: const ValueKey('intro-skip'),
                    onPressed: widget.onDone,
                    child: Text(s.introSkip),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    for (final (icon, title, text, colors) in pages)
                      SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                        child: Column(
                          children: [
                            Container(
                              width: 160,
                              height: 160,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: colors),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.first.withValues(alpha: 0.45),
                                    blurRadius: 40,
                                    offset: const Offset(0, 16),
                                  ),
                                ],
                              ),
                              child: Icon(icon, size: 80, color: Colors.white),
                            ),
                            const SizedBox(height: 40),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              text,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _page ? 26 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: i == _page ? AppColors.brandGradient : null,
                        color: i == _page ? null : scheme.outlineVariant,
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: GlowButton(
                  key: const ValueKey('intro-next'),
                  onPressed: _next,
                  icon: _page == 2 ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                  label: _page == 2 ? s.introStart : s.introNext,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
