import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../auth/auth_gate.dart';
import '../auth/auth_service.dart';
import '../auth/auth_storage.dart';
import '../legal/legal_page.dart';
import '../map/friend_location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/push/push_service.dart';
import '../../shared/sound_effects.dart';
import 'profile_edit_page.dart';

class SettingsPage extends StatefulWidget {
  final AppUser? user;

  const SettingsPage({super.key, this.user});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _deletingAccount = false;
  bool _shareLocation = false;
  bool _locationLoading = false;
  bool _soundEffects = SoundEffects.instance.enabled;
  // Pushmeldingen: de schakelaar verschijnt alleen als Firebase is ingericht.
  bool _pushSupported = false;
  bool _push = PushService.instance.isActive;
  bool _pushBusy = false;
  final _authService = AuthService();
  final _friendLocationService = FriendLocationService();
  late AppUser? _user;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _loadLocationSharing();
    SoundEffects.instance.init().then((_) {
      if (mounted) setState(() => _soundEffects = SoundEffects.instance.enabled);
    });
    PushService.instance.isSupported().then((supported) {
      if (!mounted) return;
      setState(() {
        _pushSupported = supported;
        _push = PushService.instance.isActive;
      });
    });
  }

  Future<void> _toggleSoundEffects(bool value) async {
    setState(() => _soundEffects = value);
    await SoundEffects.instance.setEnabled(value);
  }

  Future<void> _togglePush(bool value) async {
    setState(() => _pushBusy = true);
    var ok = true;
    if (value) {
      ok = await PushService.instance.enable();
    } else {
      await PushService.instance.disable();
    }
    if (!mounted) return;
    setState(() {
      _pushBusy = false;
      _push = PushService.instance.isActive;
    });
    if (value && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          'Meldingen aanzetten lukte niet. Sta meldingen voor BierKompas toe in de instellingen van je telefoon of browser en probeer het opnieuw.',
        ),
      ));
    }
  }

  Future<void> _loadLocationSharing() async {
    final enabled = await _friendLocationService.isSharingEnabled();
    if (!mounted) return;
    setState(() => _shareLocation = enabled);
  }

  Future<void> _toggleLocationSharing(bool value) async {
    setState(() => _locationLoading = true);
    try {
      await _friendLocationService.setSharingEnabled(value);
      if (!mounted) return;
      setState(() => _shareLocation = value);
    } on FriendLocationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Future<void> _editProfile() async {
    final updated = await Navigator.of(context).push<AppUser>(
      MaterialPageRoute(builder: (_) => ProfileEditPage(user: _user)),
    );
    if (updated != null && mounted) {
      setState(() => _user = updated);
    }
  }

  static const _bg = Color(0xFF1E1712);
  static const _card = Color(0xFF2C221C);
  static const _gold = Color(0xFFD4B28C);
  static const _cream = Color(0xFFEFE6DD);
  static const _muted = Color(0xFF9E8A7D);
  static const _divider = Color(0xFF49382E);

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _card,
        title: Text('Uitloggen', style: GoogleFonts.playfairDisplay(color: _cream, fontWeight: FontWeight.bold)),
        content: Text(
          'Weet je zeker dat je wilt uitloggen?',
          style: GoogleFonts.inter(color: _muted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Annuleren', style: GoogleFonts.inter(color: _muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Uitloggen', style: GoogleFonts.inter(color: _gold, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await AuthStorage.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthGate()),
      (route) => false,
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _card,
        title: Text('Account verwijderen', style: GoogleFonts.playfairDisplay(color: _cream, fontWeight: FontWeight.bold)),
        content: Text(
          'Weet je zeker dat je je account wilt verwijderen? Al je gegevens worden permanent verwijderd. Dit kan niet ongedaan worden gemaakt.',
          style: GoogleFonts.inter(color: _muted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Annuleren', style: GoogleFonts.inter(color: _muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Verwijderen', style: GoogleFonts.inter(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _deletingAccount = true);
    try {
      await _authService.deleteAccount();
      await AuthStorage.clear();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthGate()),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _deletingAccount = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = BkLayout.horizontalPadding(
      MediaQuery.sizeOf(context).width,
      maxWidth: BkLayout.readingMaxWidth,
    );
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(title: const Text('Instellingen')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, BkSpace.xl, side, BkSpace.xl),
          children: [

            _sectionTitle('Account'),
            _sectionCard([
              _infoTile(icon: Icons.person_outline, label: 'Naam', value: _user?.name ?? '-'),
              const Divider(color: _divider, height: 1),
              _infoTile(icon: Icons.mail_outline, label: 'E-mail', value: _user?.email ?? '-'),
              const Divider(color: _divider, height: 1),
              _navTile(
                icon: Icons.edit_outlined,
                title: 'Profiel bewerken',
                onTap: _editProfile,
              ),
            ]),
            const SizedBox(height: 24),

            _sectionTitle('Voorkeuren'),
            _sectionCard([
              _switchTile(
                icon: Icons.location_on_outlined,
                title: 'Deel mijn locatie met vrienden',
                subtitle: 'Laat bevestigde vrienden je live locatie zien op de kaart ("Bierliefhebbers in de buurt").',
                value: _shareLocation,
                onChanged: _locationLoading ? (_) {} : _toggleLocationSharing,
              ),
              const Divider(color: _divider, height: 1),
              _switchTile(
                icon: Icons.volume_up_outlined,
                title: 'Geluidseffecten',
                subtitle: 'Korte geluidjes bij het versturen en ontvangen van chatberichten en bij proosten.',
                value: _soundEffects,
                onChanged: _toggleSoundEffects,
              ),
              if (_pushSupported) ...[
                const Divider(color: _divider, height: 1),
                _switchTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Pushmeldingen',
                  subtitle: 'Een melding met geluid bij chat, proost en gedeelde tips, ook als BierKompas dicht is.',
                  value: _push,
                  onChanged: _pushBusy ? (_) {} : _togglePush,
                ),
              ],
            ]),
            const SizedBox(height: 24),

            _sectionTitle('Privacy & Juridisch'),
            _sectionCard([
              _navTile(
                icon: Icons.description_outlined,
                title: 'Algemene Voorwaarden',
                onTap: () => LegalPage.open(context, LegalDocument.terms),
              ),
              const Divider(color: _divider, height: 1),
              _navTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacybeleid',
                onTap: () => LegalPage.open(context, LegalDocument.privacy),
              ),
              const Divider(color: _divider, height: 1),
              _navTile(
                icon: Icons.verified_user_outlined,
                title: 'Voorwaardenversie $termsVersion · Privacyversie $privacyVersion',
                onTap: null,
              ),
            ]),
            const SizedBox(height: 24),

            _sectionTitle('Account acties'),
            _sectionCard([
              _navTile(
                icon: Icons.logout,
                title: 'Uitloggen',
                onTap: _confirmLogout,
              ),
              const Divider(color: _divider, height: 1),
              _navTile(
                icon: Icons.delete_outline,
                title: _deletingAccount ? 'Account verwijderen...' : 'Account verwijderen',
                titleColor: Colors.redAccent,
                onTap: _deletingAccount ? null : _confirmDeleteAccount,
              ),
            ]),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        title,
        style: GoogleFonts.inter(color: _gold, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }

  Widget _sectionCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }

  Widget _infoTile({required IconData icon, required String label, required String value}) {
    return ListTile(
      leading: Icon(icon, color: _muted),
      title: Text(label, style: GoogleFonts.inter(color: _muted, fontSize: 12)),
      subtitle: Text(value, style: GoogleFonts.inter(color: _cream, fontSize: 14, fontWeight: FontWeight.w600)),
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      activeColor: _gold,
      secondary: Icon(icon, color: _muted),
      title: Text(title, style: GoogleFonts.inter(color: _cream, fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: GoogleFonts.inter(color: _muted, fontSize: 11)),
    );
  }

  Widget _navTile({
    required IconData icon,
    required String title,
    VoidCallback? onTap,
    Color? titleColor,
  }) {
    return ListTile(
      leading: Icon(icon, color: titleColor ?? _muted),
      title: Text(
        title,
        style: GoogleFonts.inter(color: titleColor ?? _cream, fontSize: 14, fontWeight: FontWeight.w600),
      ),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right, color: _muted),
      onTap: onTap,
    );
  }
}
