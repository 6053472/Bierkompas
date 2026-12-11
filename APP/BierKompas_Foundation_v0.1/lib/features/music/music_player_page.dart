import 'dart:async';
import 'dart:ui' show ImageFilter, PointerDeviceKind;

import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart' as yt;

import '../../shared/cover_image.dart';
import 'music.dart';

const _background = Color(0xFF16100D);
const _cardColor = Color(0xFF2C221C);
const _primary = Color(0xFFD4B28C);
const _onPrimary = Color(0xFF1E1712);
const _onSurface = Color(0xFFEFE6DD);
const _onSurfaceVariant = Color(0xFF9E8A7D);

/// Speler voor Brouwers Beats, opgezet als de SchuimKraag TV-reel: elk nummer
/// vult het scherm, omhoog/omlaag swipen (of de pijlknoppen rechts) gaat naar
/// het volgende/vorige nummer, en aan het eind van een nummer start het
/// volgende vanzelf.
///
/// Een nummer speelt af met een eigen audiobestand (bevestigde rechten, zie
/// [Song.playsInApp]) of, net als de video's in SchuimKraag TV, met de
/// officiële YouTube-speler als de luisterlink een YouTube-link is
/// ([Song.youtubeId]). Het geluid stopt zodra je de speler sluit of de app
/// naar de achtergrond gaat (geen achtergrondaudio).
class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({super.key, required this.playlist, this.initialIndex = 0});

  final List<Song> playlist;
  final int initialIndex;

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> with WidgetsBindingObserver {
  final _audio = ap.AudioPlayer(playerId: 'brouwers_beats');
  late final PageController _pageController;
  late int _index;
  final List<StreamSubscription<dynamic>> _audioSubscriptions = [];
  final List<StreamSubscription<dynamic>> _youtubeSubscriptions = [];
  yt.YoutubePlayerController? _youtube;

  bool _playing = false;
  bool _muted = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  // Deel van de YouTube-video dat al geladen is (0..1), voor spoelen op web.
  double _loadedFraction = 0;
  bool _loading = false;
  String? _error;
  double? _dragValue;

  // Elke keer dat een nummer geladen wordt, telt dit op; gebeurtenissen van
  // een vorig nummer worden daarmee genegeerd.
  int _loadToken = 0;
  // Voorkomt dat het einde van een nummer twee keer "volgende" geeft.
  bool _advancing = false;

  Song get _current => widget.playlist[_index];
  bool get _currentUsesAudio => _current.playsInApp;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.playlist.length - 1);
    _pageController = PageController(initialPage: _index);
    WidgetsBinding.instance.addObserver(this);
    _audio.setReleaseMode(ap.ReleaseMode.stop);
    _audioSubscriptions.addAll([
      _audio.onPlayerStateChanged.listen((s) {
        if (mounted && _currentUsesAudio) setState(() => _playing = s == ap.PlayerState.playing);
      }),
      _audio.onPositionChanged.listen((p) {
        if (mounted && _currentUsesAudio) setState(() => _position = p);
      }),
      _audio.onDurationChanged.listen((d) {
        if (mounted && _currentUsesAudio) setState(() => _duration = d);
      }),
      _audio.onPlayerComplete.listen((_) {
        if (_currentUsesAudio) _onTrackEnded();
      }),
    ]);
    _load(autoPlay: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _audioSubscriptions) {
      s.cancel();
    }
    _closeYoutube();
    _audio.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      if (!_playing) return;
      if (_currentUsesAudio) {
        _audio.pause();
      } else {
        _youtube?.pauseVideo();
      }
    }
  }

  void _closeYoutube() {
    for (final s in _youtubeSubscriptions) {
      s.cancel();
    }
    _youtubeSubscriptions.clear();
    final old = _youtube;
    _youtube = null;
    old?.close();
  }

  Future<void> _load({required bool autoPlay}) async {
    final token = ++_loadToken;
    _advancing = false;
    final song = _current;
    setState(() {
      _loading = true;
      _error = null;
      _playing = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _loadedFraction = 0;
      _dragValue = null;
    });
    _closeYoutube();
    try {
      await _audio.stop();
    } catch (_) {}

    if (song.playsInApp) {
      try {
        await _audio.setSource(ap.UrlSource(song.audioUrl!.trim()));
        await _audio.setVolume(_muted ? 0 : 1);
        if (autoPlay && token == _loadToken) await _audio.resume();
      } catch (_) {
        // Ook een browser die automatisch afspelen blokkeert komt hier: dan
        // start de gebruiker het nummer met de afspeelknop.
        if (mounted && token == _loadToken && !autoPlay) setState(() => _error = 'Dit nummer kon niet worden afgespeeld.');
      } finally {
        if (mounted && token == _loadToken) setState(() => _loading = false);
      }
      return;
    }

    final videoId = song.youtubeId;
    if (videoId == null) {
      setState(() {
        _loading = false;
        _error = 'Dit nummer kan niet in de app worden afgespeeld.';
      });
      return;
    }
    final controller = yt.YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: autoPlay,
      params: yt.YoutubePlayerParams(
        // De bediening loopt via de knoppen van de speler hieronder.
        showControls: false,
        showFullscreenButton: false,
        showVideoAnnotations: false,
        strictRelatedVideos: true,
        enableCaption: false,
        playsInline: true,
        mute: _muted,
        loop: false,
      ),
    );
    _youtube = controller;
    _youtubeSubscriptions.addAll([
      controller.stream.listen((value) {
        if (!mounted || _youtube != controller) return;
        final state = value.playerState;
        setState(() {
          _playing = state == yt.PlayerState.playing;
          final d = value.metaData.duration;
          if (d > Duration.zero) _duration = d;
          if (value.hasError) _error = 'Deze video mag niet in de app worden afgespeeld.';
        });
        if (state == yt.PlayerState.playing && _duration == Duration.zero) _requestYoutubeDuration(controller);
        if (state == yt.PlayerState.ended) _onTrackEnded();
      }),
      controller.videoStateStream.listen((videoState) {
        if (!mounted || _youtube != controller) return;
        _loadedFraction = videoState.loadedFraction;
        setState(() => _position = videoState.position);
      }),
    ]);
    setState(() => _loading = false);
  }

  // Op web vult de YouTube-package de duur niet altijd in (twee gelijktijdige
  // vragen aan de speler krijgen daar hetzelfde antwoord). Daarom de duur
  // los en iets later opvragen als die na het starten nog ontbreekt.
  bool _durationRequestBusy = false;
  Future<void> _requestYoutubeDuration(yt.YoutubePlayerController controller) async {
    if (_durationRequestBusy) return;
    _durationRequestBusy = true;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        await Future<void>.delayed(Duration(milliseconds: 400 + attempt * 600));
        if (!mounted || _youtube != controller || _duration > Duration.zero) return;
        final seconds = await controller.duration.timeout(const Duration(seconds: 3), onTimeout: () => 0);
        if (!mounted || _youtube != controller) return;
        if (seconds > 0) {
          setState(() => _duration = Duration(milliseconds: (seconds * 1000).round()));
          return;
        }
      }
    } catch (_) {
      // Geen duur bekend: de balk blijft dan uit, afspelen werkt gewoon.
    } finally {
      _durationRequestBusy = false;
    }
  }

  /// Einde van een nummer: door naar het volgende, net als SchuimKraag TV.
  /// Na het laatste nummer gaat de speler terug naar het begin en stopt.
  void _onTrackEnded() {
    if (_advancing) return;
    _advancing = true;
    if (_index < widget.playlist.length - 1) {
      _goTo(_index + 1);
      return;
    }
    if (_currentUsesAudio) {
      _audio.seek(Duration.zero);
    } else {
      final controller = _youtube;
      if (controller != null) {
        _youtubeSeek(controller, 0);
        controller.pauseVideo();
      }
    }
    setState(() {
      _playing = false;
      _position = Duration.zero;
    });
    _advancing = false;
  }

  Future<void> _togglePlay() async {
    try {
      if (_currentUsesAudio) {
        if (_playing) {
          await _audio.pause();
        } else if (_audio.state == ap.PlayerState.paused || _audio.state == ap.PlayerState.completed) {
          await _audio.resume();
        } else {
          await _load(autoPlay: false);
          await _audio.resume();
        }
      } else {
        final controller = _youtube;
        if (controller == null) {
          await _load(autoPlay: true);
        } else if (_playing) {
          await controller.pauseVideo();
        } else {
          await controller.playVideo();
        }
      }
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) setState(() => _error = 'Dit nummer kon niet worden afgespeeld.');
    }
  }

  Future<void> _seek(double milliseconds) async {
    if (_currentUsesAudio) {
      await _audio.seek(Duration(milliseconds: milliseconds.round()));
    } else {
      final controller = _youtube;
      if (controller == null) return;
      await _youtubeSeek(controller, milliseconds / 1000);
      // Direct tonen; de speler meldt de nieuwe positie pas bij het afspelen.
      if (mounted && _youtube == controller) setState(() => _position = Duration(milliseconds: milliseconds.round()));
    }
  }

  // De webversie van de YouTube-package voert alleen speleropdrachten met één
  // argument uit; seekTo(sec, true) wordt daar stil genegeerd. Op web daarom
  // seekTo(sec) direct; op Android de normale aanroep.
  Future<void> _youtubeSeek(yt.YoutubePlayerController controller, double seconds) async {
    if (kIsWeb) {
      final total = _duration.inMilliseconds / 1000;
      final videoId = widget.playlist[_index].youtubeId;
      final buffered = total <= 0 || seconds <= total * _loadedFraction || seconds < 1;
      if (buffered || videoId == null) {
        await controller.webViewController.runJavaScript('player.seekTo(${seconds.toStringAsFixed(2)});');
      } else {
        // Buiten het geladen deel: zonder "allowSeekAhead" haalt de speler
        // niets nieuws op. Daarom de video vanaf dat punt opnieuw laden
        // (één objectargument, dat de webspeler wel doorgeeft).
        final args = '{"videoId":"$videoId","startSeconds":${seconds.toStringAsFixed(2)}}';
        await controller.webViewController.runJavaScript(
            _playing ? 'player.loadVideoById($args);' : 'player.cueVideoById($args);');
      }
    } else {
      await controller.seekTo(seconds: seconds, allowSeekAhead: true);
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    if (_currentUsesAudio) {
      _audio.setVolume(_muted ? 0 : 1);
    } else {
      _muted ? _youtube?.mute() : _youtube?.unMute();
    }
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.playlist.length) return;
    _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _onPageChanged(int index) {
    setState(() => _index = index);
    _load(autoPlay: true);
  }

  Future<void> _openExternally(Song song) async {
    final raw = song.listenUrl.trim();
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kon "${song.title}" niet openen.')));
    }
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
          ScrollConfiguration(
            // Ook met de muis (web/desktop) te slepen, zoals SchuimKraag TV.
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
            ),
            child: PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.vertical,
              itemCount: widget.playlist.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, i) => _buildPage(widget.playlist[i], i == _index),
            ),
          ),
          // Bovenaan: terug, titel en positie in de lijst.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
              child: Row(
                children: [
                  _RoundButton(icon: Icons.arrow_back, tooltip: 'Terug', onTap: () => Navigator.of(context).maybePop()),
                  Expanded(
                    child: Text(
                      'Brouwers Beats',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.playfairDisplay(color: _onSurface, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 42),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '${_index + 1}/${widget.playlist.length}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: _onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Rechts: vorige/volgende en geluid aan/uit, zoals SchuimKraag TV.
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.centerRight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RoundButton(
                      icon: Icons.keyboard_arrow_up,
                      tooltip: 'Vorig nummer',
                      onTap: _index > 0 ? () => _goTo(_index - 1) : null,
                    ),
                    const SizedBox(height: 10),
                    _RoundButton(
                      icon: _muted ? Icons.volume_off : Icons.volume_up,
                      tooltip: _muted ? 'Geluid aan' : 'Geluid uit',
                      onTap: _toggleMute,
                    ),
                    const SizedBox(height: 10),
                    _RoundButton(
                      icon: Icons.keyboard_arrow_down,
                      tooltip: 'Volgend nummer',
                      onTap: _index < widget.playlist.length - 1 ? () => _goTo(_index + 1) : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _coverFallbackUrl(Song song) {
    if (song.coverUrl != null && song.coverUrl!.isNotEmpty) return song.coverUrl;
    final id = song.youtubeId;
    return id == null ? null : 'https://img.youtube.com/vi/$id/hqdefault.jpg';
  }

  Widget _cover(Song song, {int? cacheHeight}) {
    if (song.coverAsset.isNotEmpty || (song.coverUrl?.isNotEmpty ?? false)) {
      return CoverImage(asset: song.coverAsset, url: song.coverUrl, fit: BoxFit.cover, cacheHeight: cacheHeight);
    }
    final fallback = _coverFallbackUrl(song);
    if (fallback == null) return Container(color: _cardColor);
    return Image.network(
      fallback,
      fit: BoxFit.cover,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      errorBuilder: (_, __, ___) => Container(color: _cardColor),
    );
  }

  Widget _buildMedia(Song song, bool active) {
    final controller = _youtube;
    if (active && !song.playsInApp && controller != null) {
      // De officiële YouTube-speler, net als in SchuimKraag TV.
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: yt.YoutubePlayer(key: ObjectKey(controller), controller: controller, aspectRatio: 16 / 9),
      );
    }
    final isVideo = !song.playsInApp && song.youtubeId != null;
    return AspectRatio(
      aspectRatio: isVideo ? 16 / 9 : 1,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(isVideo ? 16 : 20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30, offset: const Offset(0, 12))],
        ),
        clipBehavior: Clip.antiAlias,
        child: _cover(song, cacheHeight: 900),
      ),
    );
  }

  Widget _buildPage(Song song, bool active) {
    final max = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    // Zolang de duur onbekend is staat de balk aan het begin.
    final value = _duration == Duration.zero ? 0.0 : (_dragValue ?? _position.inMilliseconds.toDouble()).clamp(0.0, max);
    final canOpenExternally = !song.playsInApp && song.youtubeId != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Vervaagde hoes als achtergrond.
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: _cover(song, cacheHeight: 400),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_background.withValues(alpha: 0.6), _background.withValues(alpha: 0.96)],
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                // Rechts ruimte voor de ronde knoppen, zoals in SchuimKraag TV.
                padding: const EdgeInsets.fromLTRB(24, 64, 68, 24),
                child: Column(
                  children: [
                    Expanded(child: Center(child: _buildMedia(song, active))),
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: _cardColor.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(999)),
                        child: Text(song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(color: _primary, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(song.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.playfairDisplay(color: _onSurface, fontSize: 22, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 12),
                    if (active) ...[
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: _primary,
                          inactiveTrackColor: _onSurfaceVariant.withValues(alpha: 0.3),
                          thumbColor: _primary,
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          min: 0,
                          max: max,
                          value: value,
                          onChanged: _duration == Duration.zero ? null : (v) => setState(() => _dragValue = v),
                          onChangeEnd: (v) async {
                            await _seek(v);
                            if (mounted) setState(() => _dragValue = null);
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_format(_dragValue != null ? Duration(milliseconds: value.round()) : _position), style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 12)),
                            Text(_duration == Duration.zero ? '--:--' : _format(_duration),
                                style: GoogleFonts.inter(color: _onSurfaceVariant, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Vorige',
                            onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
                            icon: const Icon(Icons.skip_previous_rounded),
                            color: _onSurface,
                            disabledColor: _onSurfaceVariant.withValues(alpha: 0.4),
                            iconSize: 38,
                          ),
                          const SizedBox(width: 14),
                          SizedBox(
                            width: 68,
                            height: 68,
                            child: Material(
                              color: _primary,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _loading ? null : _togglePlay,
                                child: Center(
                                  child: _loading
                                      ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: _onPrimary))
                                      : Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                          color: _onPrimary, size: 40, semanticLabel: _playing ? 'Pauzeren' : 'Afspelen'),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          IconButton(
                            tooltip: 'Volgende',
                            onPressed: _index < widget.playlist.length - 1 ? () => _goTo(_index + 1) : null,
                            icon: const Icon(Icons.skip_next_rounded),
                            color: _onSurface,
                            disabledColor: _onSurfaceVariant.withValues(alpha: 0.4),
                            iconSize: 38,
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!, textAlign: TextAlign.center, style: GoogleFonts.inter(color: Colors.redAccent, fontSize: 13)),
                        if (canOpenExternally)
                          TextButton.icon(
                            onPressed: () => _openExternally(song),
                            icon: const Icon(Icons.open_in_new, size: 16, color: _primary),
                            label: Text('Openen op YouTube', style: GoogleFonts.inter(color: _primary, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ronde, halfdoorzichtige knop, gelijk aan die in SchuimKraag TV.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, this.tooltip});

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: onTap == null ? 0.25 : 0.55), shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white.withValues(alpha: onTap == null ? 0.35 : 1), size: 24),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
