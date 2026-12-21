import 'package:onespace/theme/space_icon.dart';

import '../profile/account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_redirect.dart';
import 'access_page.dart';

import 'package:onespace/l10n/phrases.dart';

/// Signed-out password recovery. Email delivery depends on Supabase Auth settings.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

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
    void back() => Navigator.of(context).maybePop();
    return AccessPage(
      title: tt(_sent ? 'Check your email' : 'Forgot your password?'),
      icon: Icons.mark_email_read_outlined,
      loading: _sending,
      cancel: back,
      action: _sent
          ? null
          : FilledButton.icon(
              icon: const SpaceIcon(Icons.send_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              onPressed: _sending ? null : _requestReset,
              label: Text(
                _sending ? tt('Sending...') : tt('Send recovery link'),
                textAlign: TextAlign.center,
              ),
            ),
      children: [
        Text(
          tt(
            _sent
                ? 'If that email address has an account, follow the '
                      'recovery link. Open the link on this device '
                      'to return to OneSpace.'
                : 'We will send a recovery link to your account email.',
          ),
        ),
        const SizedBox(height: 15),
        if (_sent)
          Text(
            tt(
              'Your current password remains valid until the new one is successfully saved.',
            ),
          )
        else
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_sending) _requestReset();
            },
            decoration: InputDecoration(
              prefixIcon: const SpaceIcon(Icons.alternate_email, size: 20),
              floatingLabelBehavior: FloatingLabelBehavior.always,
              labelText: tt('Email address'),
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AccountNotice(tt(_error!), error: true),
        ],
        const SizedBox(height: 12),
        AccessLink(
          icon: Icons.person_outline,
          label: tt('Back to sign in'),
          onPressed: back,
        ),
        const AccessHelp(),
      ],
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

  bool hideNew = true;
  bool hideConfirmation = true;

  @override
  Widget build(BuildContext context) {
    Widget passwordField({required bool first}) {
      final hidden = first ? hideNew : hideConfirmation;
      return TextField(
        controller: first ? _password : _confirmation,
        textInputAction: first ? TextInputAction.next : TextInputAction.done,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: hidden,
        autofillHints: const [AutofillHints.newPassword],
        decoration: InputDecoration(
          labelText: first
              ? tt('New password (8+ characters)')
              : tt('Confirm new password'),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          prefixIcon: const SpaceIcon(Icons.lock_outline, size: 20),
          suffixIcon: IconButton(
            tooltip: hidden ? tt('Show passwords') : tt('Hide passwords'),
            icon: SpaceIcon(
              hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(() {
              if (first) {
                hideNew = !hidden;
              } else {
                hideConfirmation = !hidden;
              }
            }),
          ),
        ),
      );
    }

    return AccessPage(
      title: tt('Set a new password'),
      icon: Icons.lock_outline_rounded,
      loading: _busy,
      action: FilledButton(
        onPressed: _busy ? null : _updatePassword,
        child: Text(_busy ? tt('Updating...') : tt('Update password')),
      ),
      children: [
        Text(tt('Choose a new password to finish account recovery.')),
        const SizedBox(height: 14),
        AutofillGroup(
          child: Column(
            children: [
              passwordField(first: true),
              const SizedBox(height: 12),
              passwordField(first: false),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AccountNotice(tt(_error!), error: true),
        ],
        const SizedBox(height: 14),
        AccountNotice(
          tt(
            'Your current password remains valid until the new one is successfully saved.',
          ),
          icon: Icons.verified_user_outlined,
        ),
        AccessLink(
          icon: Icons.logout_rounded,
          label: tt('Cancel recovery and sign out'),
          onPressed: _busy ? null : _cancel,
        ),
      ],
    );
  }
}
