import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:supabase_flutter/supabase_flutter.dart';

class AppUser {
  final String id;
  final String name;
  final String email;
  final String? avatarUrl;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
  });

  AppUser copyWith({
    String? name,
    String? avatarUrl,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}

class AuthException implements Exception {
  final String message;

  AuthException(this.message);

  @override
  String toString() => message;
}

class RegisterResult {
  final AppUser user;
  final bool needsEmailConfirmation;

  const RegisterResult({
    required this.user,
    required this.needsEmailConfirmation,
  });
}

const String termsVersion = '1.0';
// 1.1 (december 2026): pushmeldingen (meldingscode, Google Firebase Cloud
// Messaging). Bestaande gebruikers geven bij de volgende start opnieuw akkoord;
// hun eerdere akkoord blijft als aparte rij in user_consents bewaard.
const String privacyVersion = '1.1';

class AuthService {
  SupabaseClient get _client => Supabase.instance.client;

  // Waar Google/Outlook na het inloggen naar terugstuurt. In de app is dat de
  // deeplink bierkompas://; in de browser kan dat schema niet geopend worden
  // (de login bleef dan eindeloos laden), dus daar terug naar de webapp zelf.
  // Beide adressen moeten in Supabase onder Authentication -> URL
  // Configuration -> Redirect URLs staan.
  String get _oauthRedirect => kIsWeb ? '${Uri.base.origin}${Uri.base.path}' : 'bierkompas://login-callback';

  /// True zolang een Google/Outlook-login loopt. In de app komt de gebruiker via
  /// de deeplink terug in de draaiende app (geen herstart), dus app.dart
  /// stuurt dan zelf door naar de AuthGate zodra de sessie binnen is.
  static bool oauthPending = false;

  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    oauthPending = false;
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = response.user;

      if (user == null) {
        throw AuthException('Inloggen mislukt.');
      }

      return await _appUserFromAuth(user);
    } on AuthApiException catch (e) {
      throw AuthException(_translateAuthError(e));
    }
  }

  Future<void> loginWithGoogle() async {
    oauthPending = true;
    try {
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _oauthRedirect,
        // Altijd de accountkeuze tonen i.p.v. stil het laatst gebruikte
        // Google-account te pakken.
        queryParams: const {'prompt': 'select_account'},
      );
    } on AuthApiException catch (e) {
      oauthPending = false;
      throw AuthException(_translateAuthError(e));
    } catch (e) {
      oauthPending = false;
      throw AuthException('Google-login mislukt.');
    }
  }

  Future<void> loginWithOutlook() async {
    oauthPending = true;
    try {
      await _client.auth.signInWithOAuth(
        OAuthProvider.azure,
        scopes: 'email',
        redirectTo: _oauthRedirect,
        queryParams: const {'prompt': 'select_account'},
      );
    } on AuthApiException catch (e) {
      oauthPending = false;
      throw AuthException(_translateAuthError(e));
    } catch (e) {
      oauthPending = false;
      throw AuthException('Outlook-login mislukt.');
    }
  }

  Future<RegisterResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    oauthPending = false;
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'name': name,
        },
      );

      final user = response.user;

      if (user == null) {
        throw AuthException('Registreren mislukt.');
      }
      // Bestaat het e-mailadres al, dan geeft Supabase (met e-mailbevestiging
      // aan) geen fout maar een gebruiker zonder identities terug.
      if (user.identities != null && user.identities!.isEmpty) {
        throw AuthException('Er bestaat al een account met dit e-mailadres. Log in of herstel je wachtwoord.');
      }

      return RegisterResult(
        user: AppUser(
          id: user.id,
          name: name,
          email: email,
        ),
        needsEmailConfirmation: response.session == null,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_translateAuthError(e));
    }
  }

  Future<void> resendConfirmationEmail(String email) async {
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: email,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_translateAuthError(e));
    }
  }

  Future<AppUser> updateProfile({
    required String userId,
    required String name,
    required String email,
  }) async {
    try {
      final currentEmail = _client.auth.currentUser?.email ?? email;

      if (email != currentEmail) {
        await _client.auth.updateUser(
          UserAttributes(email: email),
        );
      }

      // Een nieuw e-mailadres geldt pas na de bevestigingslink. Tot die tijd
      // blijft het huidige adres staan; de database neemt het nieuwe adres
      // over zodra het bevestigd is (trigger in setup_alles_in_een.sql).
      await _client.from('profiles').update({
        'name': name,
      }).eq('id', userId);

      return AppUser(
        id: userId,
        name: name,
        email: currentEmail,
      );
    } on AuthApiException catch (e) {
      throw AuthException(_translateAuthError(e));
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    }
  }

  // Woonplaats staat los van AppUser: de kolom komt uit add_notifications.sql,
  // en zo blijft inloggen werken op een database waar die nog ontbreekt.
  Future<String?> fetchCity(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('city')
          .eq('id', userId)
          .maybeSingle();
      return row?['city'] as String?;
    } on PostgrestException {
      return null;
    }
  }

  Future<void> updateCity({
    required String userId,
    required String? city,
  }) async {
    try {
      await _client.from('profiles').update({'city': city}).eq('id', userId);
    } on PostgrestException catch (e) {
      throw AuthException('Woonplaats opslaan mislukt: ${e.message}');
    }
  }

  /// Heeft deze gebruiker ooit akkoord gegeven (op welke versie dan ook)?
  /// Alleen lezen; bij een fout: false (dan toont het akkoordscherm gewoon de
  /// standaardtekst).
  Future<bool> hasEarlierConsent(String userId) async {
    try {
      final rows = await _client.from('user_consents').select('id').eq('user_id', userId).limit(1);
      return (rows as List).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveConsent({
    required String userId,
  }) async {
    try {
      await _client.from('user_consents').upsert(
        {
          'user_id': userId,
          'terms_version': termsVersion,
          'privacy_version': privacyVersion,
          'accepted_at': DateTime.now().toIso8601String(),
          'age_confirmed': true,
          'lawful_alcohol_use': true,
          'accurate_account_data': true,
          'personal_account': true,
          'credentials_secure': true,
          'no_impersonation': true,
        },
        onConflict: 'user_id,terms_version,privacy_version',
      );
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<AppUser> _appUserFromAuth(User user) async {
    final profile = await _client
        .from('profiles')
        .select('name, email, avatar_url')
        .eq('id', user.id)
        .maybeSingle();

    return AppUser(
      id: user.id,
      name: profile?['name'] as String? ?? '',
      email: profile?['email'] as String? ?? user.email ?? '',
      avatarUrl: profile?['avatar_url'] as String?,
    );
  }

  Future<AppUser> getCurrentUser() async {
    final user = _client.auth.currentUser;

    if (user == null) {
      throw AuthException('Geen gebruiker gevonden.');
    }

    return _appUserFromAuth(user);
  }

  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    required String fileExt,
  }) async {
    try {
      final path = '$userId/avatar.$fileExt';

      await _client.storage.from('avatars').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: 'image/$fileExt',
        ),
      );

      final url = _client.storage.from('avatars').getPublicUrl(path);

      final bustedUrl =
          '$url?t=${DateTime.now().millisecondsSinceEpoch}';

      await _client.from('profiles').update({
        'avatar_url': bustedUrl,
      }).eq('id', userId);

      return bustedUrl;
    } on StorageException catch (e) {
      throw AuthException(e.message);
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _client.rpc('delete_account');
    } on PostgrestException catch (e) {
      throw AuthException(e.message);
    }
  }

  String _translateAuthError(AuthApiException e) {
    switch (e.code) {
      case 'invalid_credentials':
        return 'E-mailadres of wachtwoord is onjuist.';
      case 'email_not_confirmed':
        return 'Bevestig eerst je e-mailadres via de link die we je gestuurd hebben.';
      case 'user_already_exists':
        return 'Er bestaat al een account met dit e-mailadres.';
      case 'weak_password':
        return 'Wachtwoord is te zwak. Gebruik minimaal 8 tekens.';
      default:
        return e.message;
    }
  }
}