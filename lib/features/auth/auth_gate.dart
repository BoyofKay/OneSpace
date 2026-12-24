import 'package:onespace/theme/space_icon.dart';

import '../profile/account_surfaces.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../../core/auth_redirect.dart';
import '../../core/current_space_cache.dart';
import '../../l10n/onespace_locale_controller.dart';
import '../../core/preferred_currency.dart';
import '../../l10n/onespace_strings.dart';
import 'access_page.dart';

import 'package:onespace/theme/space_design.dart';

import 'password_recovery_screen.dart';
import 'remembered_accounts.dart';
import 'device_unlock.dart';
import '../../core/first_name.dart';
import '../share_in/incoming_shares.dart';
import 'app_lock.dart';
import 'session_security.dart';
import '../notifications/push_registration_gate.dart';

import 'package:onespace/l10n/phrases.dart';

import '../../core/phone_calendar_sync.dart';
import 'social_sign_in.dart';
import 'terms.dart';
import '../spaces/invitation_link_inbox.dart';
import '../../core/usage_events.dart';
import '../../core/installed_build.dart';

/// Exactly one Supabase session is persisted, and a restored session opens
/// directly. People who turned on App lock get an OS-level unlock gate first
/// ([AppLockLayer], above the Navigator). Other remembered accounts require their own credentials. We never store multiple
/// tokens or user passwords.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.signedIn});
  final Widget signedIn;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  final _lock = AppLock.instance;
  StreamSubscription<AuthState>? _subscription;
  bool _recovery = false;
  bool _sessionEnded = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lock.addListener(_lockChanged);
    final auth = Supabase.instance.client.auth;
    if (auth.currentSession != null) {
      unawaited(_openRestoredSession());
      unawaited(_loadAccountLocale());
      unawaited(_dropSessionIfAccountGone());
    }
    _subscription = auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;
        if (state.event == AuthChangeEvent.passwordRecovery) {
          setState(() => _recovery = true);
          _lock.openForPasswordReset();
          // Verified Supabase recovery callback: remove Profile and other
          // routes so that ResetPasswordScreen is immediately visible.
          _closeOpenedPages(() => _recovery && auth.currentSession != null);
        } else if (state.event == AuthChangeEvent.signedOut) {
          // Never reuse an earlier account's partner identity or space ID.
          CurrentSpaceCache.instance.clear();
          OneSpaceLocaleController.instance.selectLanguage(null);
          PreferredCurrency.reset();
          _lock.signedOut();
          IncomingShares.instance.clear();
          // Nothing private may stay open on top of the sign-in page.
          _closeOpenedPages(() => auth.currentSession == null);
          setState(() {
            _recovery = false;
            _sessionEnded = state.signOutReason == SignOutReason.sessionExpired;
          });
        } else if (state.event == AuthChangeEvent.signedIn) {
          // A refresh/restore must never bypass the locked saved-session UI.
          // Only the actual OS/password verification callback unlocks it.
          unawaited(_loadAccountLocale());
          _sessionEnded = false;
          if (!_lock.locked && !_restoring) {
            _lock.open();
            unawaited(_loadLockSetting());
          }
        }
      },
      onError: (Object error, StackTrace trace) {
        debugPrint('Temporary OneSpace auth event error.');
      },
    );
  }

  Future<void> _openRestoredSession() async {
    final auth = Supabase.instance.client.auth;
    _restoring = true;
    final userId = auth.currentUser?.id;
    final lockOn = userId != null && await DeviceUnlock.isEnabled(userId);
    _restoring = false;
    // A password reset link may have opened the app in the meantime.
    if (!mounted || auth.currentSession == null || _lock.opened) return;
    _lock.sessionRestored(lockOn: lockOn);
  }

  /// The choice belongs to the account on this phone.
  Future<void> _loadLockSetting() async {
    final auth = Supabase.instance.client.auth;
    final userId = auth.currentUser?.id;
    if (userId == null) return;
    final on = await DeviceUnlock.isEnabled(userId);
    if (mounted && auth.currentUser?.id == userId) _lock.enabled = on;
  }

  void _lockChanged() {
    if (mounted) setState(() {});
  }

  void _closeOpenedPages(bool Function() stillNeeded) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !stillNeeded()) return;
      Navigator.of(
        context,
        rootNavigator: true,
      ).popUntil((route) => route.isFirst);
    });
  }

  /// A phone can keep a saved session for an account that no longer exists
  /// (deleted, or removed by support). Ask the server once; if it says the
  /// account or session is gone, sign out on this phone so the normal sign-in
  /// screen appears.
  Future<void> _dropSessionIfAccountGone() async {
    if (await accountIsGone(Supabase.instance.client.auth)) {
      await signOutThisPhone();
    }
  }

  Future<void> _loadAccountLocale() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('locale,display_name')
          .eq('id', userId)
          .single();
      if (mounted && Supabase.instance.client.auth.currentUser?.id == userId) {
        final controller = OneSpaceLocaleController.instance;
        final chosen = controller.chosenOnSignIn;
        controller.chosenOnSignIn = null;
        if (chosen != null && chosen != profile['locale']) {
          // The language picked on the sign-in screen wins and is saved.
          await Supabase.instance.client
              .from('profiles')
              .update({'locale': chosen})
              .eq('id', userId);
          controller.selectLanguage(chosen);
        } else {
          controller.selectLanguage(profile['locale'] as String?);
        }
        final name = FirstName.of(profile['display_name'], fallback: '');
        final email = Supabase.instance.client.auth.currentUser?.email
            ?.toLowerCase();
        if (name.isNotEmpty && email != null) {
          await RememberedAccounts.saveGreeting(email, name);
        }
      }
    } catch (_) {
      // Device locale remains available when offline.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null || !mounted) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _lock.leftApp(DateTime.now());
    } else if (state == AppLifecycleState.resumed) {
      _lock.returned(DateTime.now());
      if (_lock.locked) {
        unawaited(_dropSessionIfAccountGone());
      } else {
        unawaited(PhoneCalendarSync.syncNow());
      }
    }
  }

  @override
  void dispose() {
    _lock.removeListener(_lockChanged);
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = Supabase.instance.client.auth.currentSession;
    if (_recovery && session != null) return const ResetPasswordScreen();
    if (session == null) return SignInScreen(sessionEnded: _sessionEnded);
    // Load nothing private until a restored session may open.
    if (!_lock.opened) {
      return ColoredBox(color: Theme.of(context).colorScheme.surface);
    }
    return PushRegistrationGate(child: TermsGate(child: widget.signedIn));
  }
}

/// Signs out on this phone only, the same way as Me > Sign out.
Future<void> signOutThisPhone() async {
  try {
    await UsageEvents.instance.flushBeforeSignOut();
  } catch (_) {}
  try {
    await disableCurrentPushDevice();
  } catch (_) {}
  try {
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  } catch (_) {}
}

/// Signs out every device, this phone last. Throws, and stays signed in, when
/// the server did not confirm that the other devices are out.
Future<void> signOutEverywhere() async {
  await signOutOtherDevices(
    Supabase.instance.client,
    thisDeviceId: await InstallationId.saved(),
  );
  await signOutThisPhone();
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.activeSessionEmail,
    this.onSessionUnlocked,
    this.unlockRequest = 0,
    this.sessionEnded = false,
    this.banner,
  });

  /// The same sign-in page also unlocks an existing saved session.
  /// A signed-out device cannot use biometrics as substitute server credentials.
  final String? activeSessionEmail;
  final VoidCallback? onSessionUnlocked;

  /// The phone's unlock prompt opens by itself when this is above zero and
  /// again each time it goes up. See [AppLock.unlockRequest].
  final int unlockRequest;

  /// The server ended this sign-in (unused for a long time, password changed
  /// or signed out from another device), so say why the page is here.
  final bool sessionEnded;

  /// Shown above the form: a link shared from another app while locked.
  final Widget? banner;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final nameController = TextEditingController();
  bool registering = false;
  bool loading = false;
  bool hidePassword = true;
  bool awaitingConfirmation = false;
  bool rememberAtSignup = true;
  bool agreedTerms = false;
  String? _rememberedFirstName;
  String? _rememberedEmail;
  String? error;
  String? info;

  /// One page for both cases: a locked session shows the phone unlock first
  /// and the password only when asked for or when the phone has no lock.
  bool _usePassword = false;
  bool _phonePromptOpen = false;
  bool get _locked => widget.onSessionUnlocked != null;
  bool get _phoneUnlockFirst => _locked && !_usePassword;

  @override
  void initState() {
    super.initState();
    if (widget.sessionEnded) {
      info = tt('For your security, please sign in again.');
    }
    if (widget.unlockRequest > 0) _promptSoon();
    if (widget.activeSessionEmail != null) {
      emailController.text = widget.activeSessionEmail!;
    }
    _prefillLastEmail();
    InvitationLinkInbox.instance.addListener(_invitationChanged);
  }

  @override
  void didUpdateWidget(SignInScreen old) {
    super.didUpdateWidget(old);
    if (widget.unlockRequest > old.unlockRequest) _promptSoon();
  }

  void _promptSoon() {
    if (!_locked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_deviceUnlock());
    });
  }

  void _invitationChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _prefillLastEmail() async {
    try {
      final email =
          widget.activeSessionEmail?.trim().toLowerCase() ??
          await RememberedAccounts.lastUsedEmail();
      if (mounted && email != null && emailController.text.isEmpty) {
        emailController.text = email;
        final greeting = await RememberedAccounts.greeting();
        final matching = greeting.email;
        final name = greeting.firstName;
        if (mounted &&
            matching == email &&
            name != null &&
            name.trim().isNotEmpty) {
          setState(() {
            _rememberedEmail = email;
            _rememberedFirstName = FirstName.of(name, fallback: '');
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_phonePromptOpen) unawaited(DeviceUnlock.cancel());
    emailController.dispose();
    passwordController.dispose();
    nameController.dispose();
    InvitationLinkInbox.instance.removeListener(_invitationChanged);
    super.dispose();
  }

  Future<void> _submit() async {
    if (loading || !(formKey.currentState?.validate() ?? false)) return;
    if (registering && !agreedTerms) {
      setState(
        () => error = 'Please accept the terms of use to create an account.',
      );
      return;
    }
    setState(() {
      loading = true;
      error = null;
      info = null;
    });
    final email = emailController.text.trim().toLowerCase();
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final result = await auth.signUp(
          email: email,
          password: passwordController.text,
          data: {
            'display_name': nameController.text.trim(),
            'locale': Localizations.localeOf(context).languageCode == 'ar'
                ? 'ar'
                : 'en',
            // R74: agreed on this form; recorded on the profile at first sign-in.
            'terms_version': termsVersion,
          },
          emailRedirectTo: oneSpaceAuthRedirectTo,
        );
        if (rememberAtSignup) await RememberedAccounts.remember(email);
        if (mounted && result.session == null) {
          passwordController.clear();
          setState(() {
            awaitingConfirmation = true;
            info = null;
          });
        }
      } else {
        await auth.signInWithPassword(
          email: email,
          password: passwordController.text,
        );
        TextInput.finishAutofillContext(shouldSave: true);
        // Last successful account is always shown first on the next sign-in.
        await RememberedAccounts.remember(email);
        if (mounted &&
            widget.onSessionUnlocked != null &&
            auth.currentSession != null) {
          widget.onSessionUnlocked!();
        }
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = tr(context, 'loginFailed'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _deviceUnlock() async {
    if (loading || !_locked) return;
    setState(() {
      loading = true;
      info = null;
      error = null;
    });
    try {
      if (!await DeviceUnlock.isAvailable()) {
        if (mounted) {
          setState(() {
            _usePassword = true;
            info = tt(
              'This phone has no screen lock. Use your OneSpace password, or '
              'set a screen lock in the phone settings to open OneSpace '
              'without it.',
            );
          });
        }
        return;
      }
      if (!mounted) return;
      _phonePromptOpen = true;
      final granted = await DeviceUnlock.authenticate(
        reason: tt('Unlock OneSpace'),
      );
      _phonePromptOpen = false;
      if (!mounted) return;
      if (granted) {
        widget.onSessionUnlocked!();
      } else {
        setState(
          () => info = tt(
            'Device verification was cancelled or did not succeed. '
            'You can use the password instead.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Device unlock unavailable. Use your password.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _resendConfirmation() async {
    final email = emailController.text.trim().toLowerCase();
    if (!email.contains('@')) {
      setState(() => error = tr(context, 'emailRequired'));
      return;
    }
    setState(() {
      loading = true;
      error = null;
      info = null;
    });
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email,
        emailRedirectTo: oneSpaceAuthRedirectTo,
      );
      if (mounted) setState(() => info = tr(context, 'confirmationResent'));
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = tr(context, 'loginFailed'));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (awaitingConfirmation) {
      return ConfirmEmailStep(
        email: emailController.text.trim().toLowerCase(),
        pendingInvitation: InvitationLinkInbox.instance.pendingCode != null,
        loading: loading,
        message: info,
        error: error,
        onResend: _resendConfirmation,
        onSignIn: () => setState(() {
          awaitingConfirmation = false;
          registering = false;
          passwordController.clear();
          info = null;
          error = null;
        }),
        onDifferentEmail: () => setState(() {
          awaitingConfirmation = false;
          registering = false;
          emailController.clear();
          passwordController.clear();
          info = null;
          error = null;
        }),
      );
    }

    Widget transition(Widget child) {
      if (MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context)) {
        return child;
      }
      return AnimatedSize(
        alignment: Alignment.topCenter,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        child: child,
      );
    }

    void switchMode() {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        registering = !registering;
        awaitingConfirmation = false;
        error = null;
        info = null;
      });
    }

    final knownEmail =
        _rememberedFirstName != null &&
        emailController.text.trim().toLowerCase() == _rememberedEmail;
    final greeting = knownEmail
        ? tt('Welcome back, $_rememberedFirstName')
        : tr(context, 'welcome');
    final colors = SpaceDesign.of(context);
    return PopScope(
      canPop: !registering,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && registering && !loading) switchMode();
      },
      child: AccessPage(
        title: registering ? tr(context, 'createAccount') : greeting,
        language: true,
        showTagline: true,
        loading: loading,
        support: true,
        action: FilledButton(
          key: Key(_phoneUnlockFirst ? 'loginFingerprint' : 'loginSubmit'),
          onPressed: loading
              ? null
              : _phoneUnlockFirst
              ? _deviceUnlock
              : _submit,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: Colors.white,
            backgroundColor: SpaceDesign.blue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  _phoneUnlockFirst && !loading
                      ? tt('Unlock')
                      : tr(
                          context,
                          loading
                              ? 'pleaseWait'
                              : registering
                              ? 'register'
                              : 'signIn',
                        ),
                  textAlign: TextAlign.center,
                ),
              ),
              if (loading) ...[
                const SizedBox(width: 10),
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
        ),
        secondary: [
          if (widget.onSessionUnlocked == null)
            SocialSignInButtons(
              registering: registering,
              termsAccepted: agreedTerms,
              disabled: loading,
              onNeedTerms: () => setState(
                () => error =
                    'Please accept the terms of use to create an account.',
              ),
            ),
          if (_phoneUnlockFirst)
            AccessLink(
              key: const Key('lockedUsePassword'),
              label: tt('Use my password instead'),
              onPressed: loading
                  ? null
                  : () => setState(() {
                      _usePassword = true;
                      info = null;
                    }),
            ),
          if (widget.onSessionUnlocked != null)
            TextButton(
              key: const Key('lockedUseAnotherAccount'),
              onPressed: loading
                  ? null
                  : () async {
                      setState(() => loading = true);
                      await signOutThisPhone();
                      if (mounted) {
                        setState(() => loading = false);
                      }
                    },
              child: Text(tt('Sign out and use another account')),
            ),
          if (widget.onSessionUnlocked == null)
            AccessLink(
              key: const Key('authSwitch'),
              label: registering
                  ? tt('Back to sign in')
                  : tr(context, 'needAccount'),

              onPressed: loading ? null : switchMode,
            ),
        ],
        children: [
          if (widget.banner case final banner?) ...[
            const SizedBox(height: 16),
            banner,
          ],
          if (InvitationLinkInbox.instance.pendingCode != null) ...[
            const SizedBox(height: 16),
            AccountPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const AccountGlyph(Icons.mark_email_read_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tt(
                          registering
                              ? (OneSpaceEnv.usesLegacyBackend
                                    ? 'Your partner’s invitation is saved. Create your account, confirm your email, then sign in to join automatically.'
                                    : 'Your partner’s invitation is saved. Create your account, confirm your email, then sign in to accept or decline it.')
                              : (OneSpaceEnv.usesLegacyBackend
                                    ? 'Your partner’s invitation is saved. Sign in with the invited email to join automatically.'
                                    : 'Your partner’s invitation is saved for your next sign-in. Sign in with the invited email to accept or decline it.'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          transition(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.onSessionUnlocked != null)
                  Padding(
                    padding: EdgeInsets.only(top: 5, bottom: 12),
                    child: Text(
                      _phoneUnlockFirst
                          ? tt(
                              'You are still signed in. Unlock with your face, fingerprint or phone PIN.',
                            )
                          : tt(
                              'Session locked. Use your phone PIN, fingerprint or password.',
                            ),
                    ),
                  ),
                if (_phoneUnlockFirst)
                  Text(
                    widget.activeSessionEmail ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  )
                else
                  AutofillGroup(
                    child: Form(
                      key: formKey,
                      child: Column(
                        children: [
                          if (registering) ...[
                            TextFormField(
                              controller: nameController,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.name],
                              textCapitalization: TextCapitalization.words,
                              maxLength: 80,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: colors.ink,
                              ),
                              decoration: InputDecoration(
                                labelText: tr(context, 'yourName'),
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                filled: true,
                                fillColor: colors.dark
                                    ? colors.tint('blue')
                                    : const Color(0xffe8effe),
                                floatingLabelStyle: TextStyle(
                                  color: colors.link,
                                  fontWeight: FontWeight.w700,
                                ),
                                counterText: '',
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? tr(context, 'nameRequired')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            key: const Key('loginEmail'),
                            onChanged: (_) => setState(() {}),
                            controller: emailController,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            readOnly: widget.activeSessionEmail != null,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [
                              AutofillHints.username,
                              AutofillHints.email,
                            ],
                            decoration: InputDecoration(
                              labelText: tr(context, 'email'),
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              prefixIcon: const SpaceIcon(
                                Icons.alternate_email,
                                size: 20,
                              ),
                            ),
                            validator: (value) =>
                                value == null || !value.trim().contains('@')
                                ? tr(context, 'emailRequired')
                                : null,
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, box) {
                              final field = TextFormField(
                                key: const Key('loginPassword'),
                                controller: passwordController,
                                autocorrect: false,
                                enableSuggestions: false,
                                obscureText: hidePassword,
                                autofillHints: [
                                  registering
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password,
                                ],
                                decoration: InputDecoration(
                                  labelText: tr(context, 'password'),
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                  helperText: registering
                                      ? tt('Use at least 8 characters.')
                                      : null,
                                  helperMaxLines: 2,
                                  prefixIcon: const SpaceIcon(
                                    Icons.lock_outline,
                                    size: 20,
                                  ),
                                  errorMaxLines: 4,
                                  suffixIcon: IconButton(
                                    tooltip: hidePassword
                                        ? (OneSpacePhrases.arabic
                                              ? 'إظهار كلمة المرور'
                                              : 'Show password')
                                        : (OneSpacePhrases.arabic
                                              ? 'إخفاء كلمة المرور'
                                              : 'Hide password'),
                                    icon: SpaceIcon(
                                      hidePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => hidePassword = !hidePassword,
                                    ),
                                  ),
                                ),
                                validator: (value) =>
                                    value == null || value.isEmpty
                                    ? tr(context, 'passwordRequired')
                                    : registering && value.length < 8
                                    ? tr(context, 'passwordTooShort')
                                    : null,
                              );
                              if (!_locked) return field;
                              // Keep both password icons, the whole label and
                              // the biometric action on narrow phones.
                              if (box.maxWidth < 275 ||
                                  MediaQuery.textScalerOf(context).scale(16) >
                                      20) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    field,
                                    const SizedBox(height: 10),
                                    FilledButton.tonalIcon(
                                      key: const Key('loginFingerprint'),
                                      icon: const SpaceIcon(
                                        Icons.fingerprint,
                                        size: 26,
                                      ),
                                      label: Text(
                                        tr(context, 'pinOrBiometric'),
                                        textAlign: TextAlign.center,
                                      ),
                                      onPressed: loading ? null : _deviceUnlock,
                                    ),
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: field),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: OutlinedButton(
                                      key: const Key('loginFingerprint'),
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            19,
                                          ),
                                        ),
                                        backgroundColor: Theme.of(context)
                                            .colorScheme
                                            .primaryContainer,
                                        foregroundColor: Theme.of(context)
                                            .colorScheme
                                            .onPrimaryContainer,
                                        side: BorderSide.none,
                                      ),
                                      onPressed: loading ? null : _deviceUnlock,
                                      child: SpaceIcon(
                                        Icons.fingerprint,
                                        semanticLabel: tr(
                                          context,
                                          'pinOrBiometric',
                                        ),
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          if (registering)
                            MergeSemantics(
                              child: InkWell(
                                onTap: loading
                                    ? null
                                    : () => setState(
                                        () => rememberAtSignup =
                                            !rememberAtSignup,
                                      ),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: rememberAtSignup,
                                      onChanged: loading
                                          ? null
                                          : (value) => setState(
                                              () => rememberAtSignup =
                                                  value ?? false,
                                            ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        tr(context, 'rememberEmail'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (registering)
                            TermsAgreement(
                              value: agreedTerms,
                              onChanged: loading
                                  ? null
                                  : (v) => setState(() {
                                      agreedTerms = v;
                                      error = null;
                                    }),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  AccountNotice(tt(error!), error: true),
                ],
                if (info != null) ...[
                  const SizedBox(height: 10),
                  AccountNotice(tt(info!)),
                ],
                const SizedBox(height: 10),
                if (!registering && !_phoneUnlockFirst) ...[
                  AccessLink(
                    alignEnd: true,
                    label: tr(context, 'forgotPassword'),
                    onPressed: loading
                        ? null
                        : () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            final email = emailController.text.trim();
                            Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ForgotPasswordScreen(initialEmail: email),
                              ),
                            );
                          },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 2 of signup. This is deliberately a full screen, not a message
/// underneath the still-active Create Account form.
class ConfirmEmailStep extends StatelessWidget {
  const ConfirmEmailStep({
    super.key,
    required this.email,
    required this.pendingInvitation,
    required this.loading,
    required this.message,
    required this.error,
    required this.onResend,
    required this.onSignIn,
    required this.onDifferentEmail,
  });

  final String email;
  final bool pendingInvitation;
  final bool loading;
  final String? message;
  final String? error;
  final VoidCallback onResend;
  final VoidCallback onSignIn;
  final VoidCallback onDifferentEmail;

  @override
  Widget build(BuildContext context) => AccessPage(
    title: tt('Confirm your email address'),
    loading: loading,
    children: [
      Text(tt('We sent a confirmation link to:'), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      SelectableText(
        email,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 16),
      Text(
        tt(
          'Open that email and confirm your account. Then return here and sign in.',
        ),
        textAlign: TextAlign.center,
      ),
      if (pendingInvitation) ...[
        const SizedBox(height: 16),
        AccountPanel(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              tt(
                'Your partner’s invitation is safely kept on this phone. After email confirmation and sign-in, OneSpace will finish joining the invited space. Do not create a separate space.',
              ),
            ),
          ),
        ),
      ],
      if (message != null) ...[
        const SizedBox(height: 12),
        Text(tt(message!), textAlign: TextAlign.center),
      ],
      if (error != null) ...[
        const SizedBox(height: 12),
        AccountNotice(tt(error!), error: true),
      ],
      const SizedBox(height: 24),
      FilledButton.icon(
        key: const Key('confirmationContinueToSignIn'),
        onPressed: loading ? null : onSignIn,
        icon: const SpaceIcon(Icons.login),
        label: Text(tt('I confirmed my email — Sign in')),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        key: const Key('confirmationResend'),
        onPressed: loading ? null : onResend,
        icon: const SpaceIcon(Icons.refresh),
        label: Text(tt('Resend confirmation email')),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: loading ? null : onDifferentEmail,
        child: Text(tt('Use a different email address')),
      ),
      if (loading) const LinearProgressIndicator(),
    ],
  );
}
