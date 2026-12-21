import 'package:onespace/theme/space_icon.dart';

import 'account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_redirect.dart';
import '../auth/access_page.dart';
import 'password_change_rules.dart';

import 'package:onespace/l10n/phrases.dart';

/// A dedicated subpage. The system password manager may fill the current
/// password; OneSpace never reads credentials from the password manager.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _showPasswords = false;

  // Initial state and incomplete/repeated passwords must never submit.
  bool get _canUpdate {
    final oldValue = _current.text;
    final nextValue = _next.text;
    final confirmation = _confirm.text;
    return PasswordChangeRules.canSubmit(
      current: oldValue,
      next: nextValue,
      confirmation: confirmation,
      busy: _busy,
    );
  }

  String? _error;
  final _auth = Supabase.instance.client.auth;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _update() async {
    if (_busy) return;
    if (!_canUpdate) {
      setState(
        () => _error = tt(
          'Enter your current password and a different new password '
          'of at least 8 characters, then confirm it.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.updateUser(
        UserAttributes(currentPassword: _current.text, password: _next.text),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tt('Password updated.'))));
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = tt('Unable to change password. Try again.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (_busy) return;
    final email = _auth.currentUser?.email;
    if (email == null || email.isEmpty) {
      setState(() => _error = tt('Sign in to request a password reset.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.resetPasswordForEmail(
        email,
        redirectTo: oneSpaceAuthRedirectTo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tt(
              'Check your email for the OneSpace reset link. Your current password will keep working until you successfully set a new one.',
            ),
          ),
        ),
      );
      // The verified link will take the user into the separate reset flow.
      // Close this page now to avoid covering that flow on return.
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = tt('Unable to send the reset email.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration inputDecoration(String label) => InputDecoration(
      labelText: tt(label),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      prefixIcon: const SpaceIcon(Icons.lock_outline, size: 20),
      suffixIcon: IconButton(
        tooltip: tt(_showPasswords ? 'Hide passwords' : 'Show passwords'),
        onPressed: () => setState(() => _showPasswords = !_showPasswords),
        icon: SpaceIcon(
          _showPasswords
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
      ),
    );
    return AccessPage(
      title: tt('Change password'),
      icon: Icons.shield_outlined,
      cancel: () => Navigator.of(context).pop(),
      loading: _busy,
      action: FilledButton(
        onPressed: _canUpdate ? _update : null,
        child: Text(
          _busy ? tt('Updating...') : tt('Update password'),
          textAlign: TextAlign.center,
        ),
      ),
      children: [
        AutofillGroup(
          child: Column(
            children: [
              TextField(
                controller: _current,
                onChanged: (_) => setState(() => _error = null),
                obscureText: !_showPasswords,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: inputDecoration('Current password'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _next,
                onChanged: (_) => setState(() => _error = null),
                obscureText: !_showPasswords,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: inputDecoration('New password (8+ characters)'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _confirm,
                onChanged: (_) => setState(() => _error = null),
                obscureText: !_showPasswords,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                decoration: inputDecoration('Confirm new password'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),
        AccessLink(
          icon: Icons.mark_email_read_outlined,
          label: tt('Send a reset email'),
          onPressed: _busy ? null : _reset,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: AccountNotice(_error!, error: true),
          ),
      ],
    );
  }
}
