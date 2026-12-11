import 'package:youtube_player_iframe/youtube_player_iframe.dart' show YoutubePlayerController;

/// Een biernummer uit "Brouwers Beats" (covers: assets/music/). Geen
/// Spotify-koppeling (vereist Premium voor zowel app als luisteraar) -- in
/// plaats daarvan een link om het nummer elders te beluisteren.
class Song {
  final String id;
  final String title;
  final String artist;
  final String coverAsset;
  final bool featured;

  /// Cover-URL en eigen luisterlink van een door een beheerder toegevoegd
  /// nummer (zie supabase/add_admin_content_management.sql). De vaste nummers
  /// gebruiken [coverAsset] en de zoeklink hieronder.
  final String? coverUrl;
  final String? customListenUrl;

  /// Audiobestand voor afspelen in de app (Storage-bucket "music", zie
  /// supabase/muziek_afspelen.sql) en of de beheerder heeft bevestigd dat
  /// BierKompas de afspeelrechten heeft. Alleen met beide speelt de app het
  /// nummer zelf af; anders blijft de luisterlink hieronder gelden.
  final String? audioUrl;
  final bool audioRightsConfirmed;

  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.coverAsset,
    this.featured = false,
    this.coverUrl,
    this.customListenUrl,
    this.audioUrl,
    this.audioRightsConfirmed = false,
  });

  bool get playsInApp => audioRightsConfirmed && (audioUrl?.trim().isNotEmpty ?? false);

  /// Video-id als de luisterlink van de beheerder een YouTube-link is
  /// (watch, shorts, youtu.be of YouTube Music). Zo'n nummer speelt in de app
  /// af met de officiële YouTube-speler, net als de video's in SchuimKraag TV.
  String? get youtubeId {
    final link = customListenUrl?.trim() ?? '';
    if (link.isEmpty) return null;
    var normalized = link.contains('://') ? link : 'https://$link';
    if (normalized.startsWith('http://')) normalized = 'https://${normalized.substring(7)}';
    return YoutubePlayerController.convertUrlToId(normalized);
  }

  /// Speelt dit nummer in de Brouwers Beats-speler af: met een eigen
  /// audiobestand (bevestigde rechten) of via een YouTube-luisterlink.
  bool get playsInPlayer => playsInApp || youtubeId != null;

  /// Link om het nummer te beluisteren: de ingestelde link van de beheerder,
  /// anders een zoeklink op YouTube, zodat iedereen het kan afspelen zonder
  /// abonnement of app-koppeling.
  String get listenUrl =>
      (customListenUrl != null && customListenUrl!.isNotEmpty)
          ? customListenUrl!
          : 'https://www.youtube.com/results?search_query=${Uri.encodeComponent('$artist $title')}';
}

// Geen `const`: nummers die een beheerder via de admin-pagina toevoegt worden
// bij het opstarten aan deze lijst toegevoegd (zie music_service.dart).
final List<Song> songs = [
  Song(
    id: 'bzn_mexican_divorce',
    title: 'Mexican Divorce',
    artist: 'BZN',
    coverAsset: 'assets/music/bzn_mexican_divorce.png',
    featured: true,
  ),
  Song(
    id: 'katastroof_wijven',
    title: 'Met De Wijven Niks Als Last',
    artist: 'Katastroof',
    coverAsset: 'assets/music/katastroof_wijven.png',
  ),
  Song(
    id: 'henk_wijngaard_vlam',
    title: 'Met De Vlam In De Pijp',
    artist: 'Henk Wijngaard',
    coverAsset: 'assets/music/henk_wijngaard_vlam.png',
  ),
  Song(
    id: 'rowwen_heze_bestel_mar',
    title: 'Bestel Mar',
    artist: 'Rowwen Hèze',
    coverAsset: 'assets/music/rowwen_heze_bestel_mar.png',
  ),
  Song(
    id: 'luke_combs_beer',
    title: 'Beer Never Broke My Heart',
    artist: 'Luke Combs',
    coverAsset: 'assets/music/luke_combs_beer.png',
  ),
  Song(
    id: 'mickie_krause_bier',
    title: 'Geh Mal Bier Holen',
    artist: 'Mickie Krause',
    coverAsset: 'assets/music/mickie_krause_bier.png',
  ),
  Song(
    id: 'toby_keith_redcup',
    title: 'Red Solo Cup',
    artist: 'Toby Keith',
    coverAsset: 'assets/music/toby_keith_redcup.png',
  ),
  Song(
    id: 'zztop_beerdrinkers',
    title: 'Beer Drinkers & Hell Raisers',
    artist: 'ZZ Top',
    coverAsset: 'assets/music/zztop_beerdrinkers.png',
  ),
];
