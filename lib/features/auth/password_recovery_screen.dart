import 'package:onespace/theme/space_icon.dart';

import '../profile/account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_redirect.dart';

import 'package:onespace/l10n/phrases.dart';

/// Signed-out password recovery. Email delivery depends on Supabase Auth settings.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = '', this.onBack});

  final String initialEmail;
  final VoidCallback? onBack;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _email;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _requestReset() async {
    final email = _email.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@') || email.endsWith('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: oneSpaceAuthRedirectTo,
      );
      if (mounted) setState(() => _sent = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not request a reset email. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tt('Password recovery'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                AccountCover(
                  title: tt(
                    _sent ? 'Check your email' : 'Forgot your password?',
                  ),
                  emblem: const AccountGlyph(
                    Icons.mark_email_read_outlined,
                    inverted: true,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tt(
                    _sent
                        ? 'If that email address has an account, follow the '
                              'recovery link. Open the link on this device '
                              'to return to OneSpace.'
                        : 'We will send a recovery link to your account email.',
                  ),
                ),
                if (_sent) ...[
                  const SizedBox(height: 10),
                  Text(
                    tt(
                      'Your current password remains valid until the new one is successfully saved.',
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                if (!_sent)
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      prefixIcon: const SpaceIcon(Icons.alternate_email),
                      labelText: tt('Email address'),
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  AccountNotice(tt(_error!), error: true),
                ],
                const SizedBox(height: 18),
                if (!_sent)
                  FilledButton.icon(
                    icon: const SpaceIcon(Icons.send_rounded),
                    onPressed: _sending ? null : _requestReset,
                    label: Text(
                      tt(
                        _sending ? tt('Sending...') : tt('Send recovery link'),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
                  child: Text(tt('Back to sign in')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reached only after Supabase has authenticated a password-recovery link.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    final password = _password.text;
    if (password.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (password != _confirmation.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var updated = false;
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      updated = true;
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tt('Password updated. Please sign in.'))),
      );
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => _error = updated
              ? 'Password changed, but sign out failed. Please sign out manually.'
              : e.message,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = updated
              ? 'Password changed, but sign out failed. Please sign out manually.'
              : 'Unable to update password. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tt('Set a new password'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AccountCover(
                            title: tt('Secure your OneSpace account'),
                            detail: tt(
                              'Choose a new password to finish account recovery.',
                            ),
                          ),
                          const SizedBox(height: 10),
                          AccountNotice(
                            tt(
                              'Your current password remains valid until the new one is successfully saved.',
                            ),
                            icon: Icons.verified_user_outlined,
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _password,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            enableSuggestions: false,
                            obscureText: true,
                            autofillHints: const [AutofillHints.newPassword],
                            decoration: InputDecoration(
                              labelText: tt('New password (8+ characters)'),
                              prefixIcon:
                                  MediaQuery.sizeOf(context).width < 360 ||
                                      MediaQuery.textScalerOf(context)
                                              .scale(16) >
                                          20
                                  ? null
                                  : const SpaceIcon(Icons.lock_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _confirmation,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.newPassword],
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: tt('Confirm new password'),
                              prefixIcon:
                                  MediaQuery.sizeOf(context).width < 360 ||
                                      MediaQuery.textScalerOf(context)
                                              .scale(16) >
                                          20
                                  ? null
                                  : const SpaceIcon(Icons.lock_outline_rounded),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            AccountNotice(tt(_error!), error: true),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FilledButton(
                    onPressed: _busy ? null : _updatePassword,
                    child: Text(
                      tt(_busy ? tt('Updating...') : tt('Update password')),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _cancel,
                    child: Text(tt('Cancel recovery and sign out')),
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
