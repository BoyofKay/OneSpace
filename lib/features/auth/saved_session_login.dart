import 'package:onespace/theme/space_icon.dart';

import 'remembered_accounts.dart';
import '../profile/account_surfaces.dart';
import '../../core/app_env.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/onespace_strings.dart';
import 'auth_language_switcher.dart';
import 'device_unlock.dart';
import '../../core/first_name.dart';

import 'package:onespace/l10n/phrases.dart';

/// One restored Supabase session: the user's password OR OS verification can
/// reopen it. No password, refresh token, or biometric template is saved here.
class SavedSessionLogin extends StatefulWidget {
  const SavedSessionLogin({
    super.key,
    required this.email,
    required this.onUnlocked,
    required this.onSwitchAccount,
  });
  final String email;
  final VoidCallback onUnlocked;
  final Future<void> Function() onSwitchAccount;

  @override
  State<SavedSessionLogin> createState() => _SavedSessionLoginState();
}

class _SavedSessionLoginState extends State<SavedSessionLogin> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _firstName;
  @override
  void initState() {
    super.initState();
    _loadGreeting();
  }

  Future<void> _loadGreeting() async {
    // Show the matching device-local greeting immediately, even when offline.
    // Never reuse a first name if the saved account email has changed.
    try {
      final greeting = await RememberedAccounts.greeting();
      final cachedEmail = greeting.email;
      final name = greeting.firstName;
      if (mounted &&
          cachedEmail == widget.email.trim().toLowerCase() &&
          name != null &&
          name.trim().isNotEmpty) {
        setState(() => _firstName = FirstName.of(name, fallback: ''));
      }
    } catch (_) {}
    // Best-effort profile refresh should never delay an unlock.
    try {
      final db = Supabase.instance.client;
      final id = db.auth.currentUser?.id;
      if (id == null) return;
      final r = await db
          .from('profiles')
          .select('display_name')
          .eq('id', id)
          .single();
      if (mounted && db.auth.currentUser?.id == id) {
        setState(
          () => _firstName = FirstName.of(r['display_name'], fallback: ''),
        );
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlockWithDevice() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final available = await DeviceUnlock.isAvailable();
    if (!mounted) return;
    if (!available) {
      setState(() {
        _busy = false;
        _error = tr(context, 'phoneUnlockUnavailable');
      });
      return;
    }
    final granted = await DeviceUnlock.authenticate();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = granted ? null : tr(context, 'deviceUnlockFailed');
    });
    if (granted) widget.onUnlocked();
  }

  Future<void> _unlockWithPassword() async {
    if (_busy) return;
    if (_password.text.isEmpty) {
      setState(() => _error = tr(context, 'passwordRequired'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await Supabase.instance.client.auth.signInWithPassword(
        email: widget.email,
        password: _password.text,
      );
      if (mounted && result.session != null) {
        TextInput.finishAutofillContext(shouldSave: true);
        widget.onUnlocked();
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'loginFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const AuthLanguageSwitcher(),
              const SizedBox(height: 18),
              AccountCover(
                title: tt('OneSpace'),
                detail: tr(context, 'tagline'),
                brand: true,
                photograph: 'assets/editorial/coast.jpg',
                emblem: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    OneSpaceEnv.brandMark,
                    width: 44,
                    height: 44,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                tt(
                  _firstName == null || _firstName!.isEmpty
                      ? tr(context, 'welcome')
                      : 'Welcome back, $_firstName',
                ),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(context, 'savedSessionHelp'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              AccountPanel(
                child: AutofillGroup(
                  child: Column(
                    children: [
                      TextFormField(
                        initialValue: widget.email,
                        readOnly: true,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                        ],
                        decoration: InputDecoration(
                          labelText: tr(context, 'email'),
                          prefixIcon: const SpaceIcon(Icons.alternate_email),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _password,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.password],
                              decoration: InputDecoration(
                                labelText: tr(context, 'password'),
                                prefixIcon:
                                    MediaQuery.sizeOf(context).width < 380 ||
                                        MediaQuery.textScalerOf(context)
                                                .scale(16) >
                                            20
                                    ? null
                                    : const SpaceIcon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? (OneSpacePhrases.arabic
                                            ? 'إظهار كلمة المرور'
                                            : 'Show password')
                                      : (OneSpacePhrases.arabic
                                            ? 'إخفاء كلمة المرور'
                                            : 'Hide password'),
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: SpaceIcon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              onSubmitted: (_) => _unlockWithPassword(),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: OutlinedButton(
                              key: const Key('savedSessionFingerprint'),
                              onPressed: _busy ? null : _unlockWithDevice,
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: SpaceIcon(
                                Icons.fingerprint,
                                size: 30,
                                semanticLabel: tr(context, 'pinOrBiometric'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                AccountNotice(tt(_error!), error: true),
              ],
              const SizedBox(height: 8),
              Text(
                tr(context, 'pinOrBiometric'),
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('savedSessionSignIn'),
                onPressed: _busy ? null : _unlockWithPassword,
                child: Text(tr(context, 'savedSessionPasswordAction')),
              ),
              Text(
                tr(context, 'phoneUnlockNotSetupHint'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
