import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../shared/cover_image.dart';
import 'music.dart';

const _background = Color(0xFF1E1712);
const _primary = Color(0xFFD4B28C);
const _onPrimary = Color(0xFF1E1712);
const _onSurface = Color(0xFFEFE6DD);
const _onSurfaceVariant = Color(0xFF9E8A7D);

/// Speler voor Brouwers Beats, opgezet als de SchuimKraag TV-reel: elk nummer
/// vult het scherm, omhoog/omlaag swipen gaat naar het volgende/vorige
/// nummer. Alleen nummers met [Song.playsInApp] komen hierin. Het geluid
/// stopt zodra je de speler sluit of de app naar de achtergrond gaat (geen
/// achtergrondaudio).
class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({super.key, required this.playlist, this.initialIndex = 0});

  final List<Song> playlist;
  final int initialIndex;

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> with WidgetsBindingObserver {
  final _player = AudioPlayer(playerId: 'brouwers_beats');
  late final PageController _pageController;
  late int _index;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _loading = false;
  String? _error;
  double? _dragValue;

  Song get _current => widget.playlist[_index];
  bool get _isPlaying => _state == PlayerState.playing;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.playlist.length - 1);
    _pageController = PageController(initialPage: _index);
    WidgetsBinding.instance.addObserver(this);
    _player.setReleaseMode(ReleaseMode.stop);
    _subscriptions.addAll([
      _player.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _state = s);
      }),
      _player.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      }),
      _player.onDurationChanged.listen((d) {
        if (mounted) setState(() => _duration = d);
      }),
      _player.onPlayerComplete.listen((_) => _next(autoPlay: true)),
    ]);
    _load(autoPlay: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subscriptions) {
      s.cancel();
    }
    _player.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      if (_isPlaying) _player.pause();
    }
  }

  Future<void> _load({required bool autoPlay}) async {
    final url = _current.audioUrl!.trim();
    setState(() {
      _loading = true;
      _error = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    try {
      await _player.stop();
      await _player.setSource(UrlSource(url));
      if (autoPlay) await _player.resume();
    } catch (_) {
      // Ook een browser die automatisch afspelen blokkeert komt hier: dan
      // start de gebruiker het nummer met de afspeelknop.
      if (mounted && !autoPlay) setState(() => _error = 'Dit nummer kon niet worden afgespeeld.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _togglePlay() async {
    try {
      if (_isPlaying) {
        await _player.pause();
      } else if (_state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _load(autoPlay: false);
        await _player.resume();
      }
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) setState(() => _error = 'Dit nummer kon niet worden afgespeeld.');
    }
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.playlist.length) return;
    _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _next({bool autoPlay = false}) {
    if (_index < widget.playlist.length - 1) {
      _goTo(_index + 1);
    } else if (autoPlay) {
      // Laatste nummer afgelopen: terug naar het begin van dit nummer.
      _player.seek(Duration.zero);
    }
  }

  void _onPageChanged(int index) {
    setState(() => _index = index);
    _load(autoPlay: true);
  }

  static String _format(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: widget.playlist.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, i) => _buildPage(widget.playlist[i], i == _index),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Sluiten',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.keyboard_arrow_down, color: _onSurface, size: 32),
                  ),
                  Expanded(
                    child: Text(
                      'Brouwers Beats',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.playfairDisplay(color: _onSurface, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    '${_index + 1}/${widget.playlist.length}',
                    style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPage(Song song, bool active) {
    final max = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final value = (_dragValue ?? _position.inMilliseconds.toDouble()).clamp(0.0, max);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Vervaagde hoes als achtergrond, zoals de video's in SchuimKraag TV.
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: CoverImage(asset: song.coverAsset, url: song.coverUrl, fit: BoxFit.cover, cacheHeight: 400),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_background.withValues(alpha: 0.55), _background.withValues(alpha: 0.95)],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 64, 28, 28),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30, offset: const Offset(0, 12))],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: CoverImage(asset: song.coverAsset, url: song.coverUrl, fit: BoxFit.cover, cacheHeight: 900),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(song.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.playfairDisplay(color: _onSurface, fontSize: 26, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(song.artist,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 15)),
                const SizedBox(height: 20),
                if (active) ...[
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: _primary,
                      inactiveTrackColor: _onSurfaceVariant.withValues(alpha: 0.3),
                      thumbColor: _primary,
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      min: 0,
                      max: max,
                      value: value,
                      onChanged: _duration == Duration.zero ? null : (v) => setState(() => _dragValue = v),
                      onChangeEnd: (v) async {
                        await _player.seek(Duration(milliseconds: v.round()));
                        if (mounted) setState(() => _dragValue = null);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_format(Duration(milliseconds: value.round())), style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 12)),
                        Text(_format(_duration), style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Vorige',
                        onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
                        icon: const Icon(Icons.skip_previous_rounded),
                        color: _onSurface,
                        disabledColor: _onSurfaceVariant.withValues(alpha: 0.4),
                        iconSize: 40,
                      ),
                      const SizedBox(width: 18),
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: Material(
                          color: _primary,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _loading ? null : _togglePlay,
                            child: Center(
                              child: _loading
                                  ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: _onPrimary))
                                  : Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                      color: _onPrimary, size: 42, semanticLabel: _isPlaying ? 'Pauzeren' : 'Afspelen'),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      IconButton(
                        tooltip: 'Volgende',
                        onPressed: _index < widget.playlist.length - 1 ? () => _goTo(_index + 1) : null,
                        icon: const Icon(Icons.skip_next_rounded),
                        color: _onSurface,
                        disabledColor: _onSurfaceVariant.withValues(alpha: 0.4),
                        iconSize: 40,
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, textAlign: TextAlign.center, style: GoogleFonts.inter(color: Colors.redAccent, fontSize: 13)),
                  ],
                  if (widget.playlist.length > 1) ...[
                    const SizedBox(height: 14),
                    Text('Swipe omhoog of omlaag voor een ander nummer',
                        style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 11)),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
