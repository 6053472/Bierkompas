import 'package:bierkompas/features/music/music.dart';
import 'package:flutter_test/flutter_test.dart';

Song _song(String? link, {String? audio, bool rights = false}) => Song(
      id: 't',
      title: 'Titel',
      artist: 'Artiest',
      coverAsset: '',
      customListenUrl: link,
      audioUrl: audio,
      audioRightsConfirmed: rights,
    );

void main() {
  group('Song.youtubeId (luisterlinks zoals in het beheer ingevuld)', () {
    test('live voorbeelden uit music_tracks', () {
      expect(_song('https://www.youtube.com/shorts/cIY20VC2m40').youtubeId, 'cIY20VC2m40');
      expect(_song('https://www.youtube.com/watch?v=NXmPrBNuQeU&list=RDNXmPrBNuQeU').youtubeId, 'NXmPrBNuQeU');
      expect(_song('https://youtu.be/oGyaYXzu1oo').youtubeId, 'oGyaYXzu1oo');
      expect(_song('https://music.youtube.com/watch?v=zqrYwNfeDeY&list=x').youtubeId, 'zqrYwNfeDeY');
    });
    test('zonder https of met http', () {
      expect(_song('www.youtube.com/watch?v=NXmPrBNuQeU').youtubeId, 'NXmPrBNuQeU');
      expect(_song('http://youtu.be/oGyaYXzu1oo').youtubeId, 'oGyaYXzu1oo');
    });
    test('geen YouTube = geen id', () {
      expect(_song(null).youtubeId, isNull);
      expect(_song('').youtubeId, isNull);
      expect(_song('https://open.spotify.com/track/abc').youtubeId, isNull);
      expect(_song('https://www.youtube.com/results?search_query=bzn').youtubeId, isNull);
    });
  });

  group('Song.playsInPlayer', () {
    test('YouTube-link speelt in de app', () {
      expect(_song('https://youtu.be/oGyaYXzu1oo').playsInPlayer, isTrue);
    });
    test('audio alleen met bevestigde rechten', () {
      expect(_song(null, audio: 'https://x/a.mp3', rights: true).playsInPlayer, isTrue);
      expect(_song(null, audio: 'https://x/a.mp3').playsInPlayer, isFalse);
    });
    test('zonder link valt terug op een YouTube-zoeklink buiten de app', () {
      final s = _song(null);
      expect(s.playsInPlayer, isFalse);
      expect(s.listenUrl, startsWith('https://www.youtube.com/results?search_query='));
    });
  });
}
