import 'core/editor_scaffold.dart' show EditorFocusPolicy;
import 'features/share_in/items_to_sort_screen.dart';
import 'theme/appearance_settings_screen.dart';

import 'package:onespace/theme/space_icon.dart';

import 'core/media_cache.dart';

import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;

import 'core/app_env.dart';
import 'core/android_startup_gate.dart';
import 'core/ios_build_configuration.dart';
import 'features/spaces/invitation_link_inbox.dart';
import 'core/preferred_currency.dart';
import 'features/share_in/shared_file_screen.dart';
import 'features/settings/account_data_screen.dart';
import 'core/voice.dart';
import 'features/support/whats_new.dart';
import 'core/voice_assistant.dart';
import 'features/coordinate/coordinate_hub.dart';
import 'features/coordinate/coordinate_screen.dart';
import 'features/hubs/experience.dart';
import 'features/hubs/illustrated_hub.dart';
import 'features/quick_add/quick_add_sheet.dart';
import 'features/trips/trips_screen.dart';
import 'features/profile/me_screen.dart';

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
// R75: the notes editor (flutter_quill) and text selection menus still use
// Flutter's built-in Material, which needs its own localizations.
import 'package:flutter_localizations/flutter_localizations.dart'
    as sdk
    show GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    as cupertino
    show GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/petal_canvas.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/auth_gate.dart';
import 'theme/onespace_appearance.dart';
import 'theme/onespace_canvas.dart';
import 'core/weather_unit_preference.dart';
import 'core/back_exit_policy.dart';
import 'features/search/global_search_screen.dart';
import 'features/share_in/share_intake_screen.dart';
import 'features/share_in/share_intake_rules.dart';
import 'features/contacts/phone_contact_bridge.dart';
import 'features/contacts/saved_contact_editor.dart';
import 'core/current_space_cache.dart';
import 'features/connect/couple_letters_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/hubs/section_hubs.dart';
import 'features/remember/remember_screen.dart';
import 'features/spaces/no_space_gate.dart';
import 'core/secure_auth_storage.dart';
import 'core/performance_timings.dart';
import 'core/error_reporter.dart';
import 'core/usage_events.dart';

import 'features/calendar/calendar_screen.dart';
import 'features/notes/notes_screen.dart';
import 'features/memories/memories_screen.dart';
import 'features/checkins/checkins_screen.dart';
import 'features/plans/plans_screen.dart';
import 'features/spaces/shared_space_screen.dart';
import 'l10n/onespace_locale_controller.dart';
import 'l10n/onespace_strings.dart';

import 'package:onespace/l10n/phrases.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 26 Nov 2026: portrait only on every phone and tablet (Android manifest and iOS
  // Info.plist say the same). Never fails start-up if the platform refuses.
  try {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  } catch (_) {}
  // Replace Flutter's unreadable black/red build-error surface with a
  // recoverable diagnostic card. Never hide the underlying exception.
  ErrorWidget.builder = (details) => OneSpaceErrorFallback(details: details);
  // R74: errors are reported automatically (no content) so testers' problems
  // are seen even when nobody writes to us.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    ErrorReporter.report(
      details.exception,
      details.stack,
      context: details.context?.toDescription(),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    ErrorReporter.report(error, stack);
    return false;
  };
  final timer = Stopwatch()..start();
  // Render a real frame before initializing secure storage and the network
  // session. Previously OneSpace displayed a blank startup while awaiting
  // Supabase.initialize(), which can be slow on a remote region.
  runApp(OneSpaceBootstrap(startupClock: timer));
  unawaited(InvitationLinkInbox.instance.start());
  // Appearance loads without blocking the first frame or auth restoration.
  OneSpaceAppearance.instance.load();
  WeatherUnitPreference.instance.load();
}

/// A visible, copyable diagnostic replaces a device-only red error surface.
/// This does not suppress the exception; it makes the root cause reportable.
class OneSpaceErrorFallback extends StatelessWidget {
  const OneSpaceErrorFallback({super.key, required this.details});
  final FlutterErrorDetails details;
  @override
  Widget build(BuildContext context) {
    // Include the first stack frames so a phone-only crash can be diagnosed
    // without deleting shared data or requiring Android developer tools.
    final text = [
      'OneSpace Flutter error',
      details.exceptionAsString(),
      if (details.library != null) 'Library: ${details.library}',
      if (details.context != null) 'Context: ${details.context}',
      if (details.stack != null)
        'Stack trace:\n' +
            details.stack.toString().split('\n').take(20).join('\n'),
    ].join('\n');
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpaceIcon(
                    Icons.report_problem_outlined,
                    size: 44,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tt('This part of OneSpace could not open'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tt(
                      'Your saved data has not been deleted. '
                      'Copy the technical details so we can identify and repair the cause.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        text,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  FilledButton.icon(
                    icon: const SpaceIcon(Icons.copy),
                    label: Text(tt('Copy error details')),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: text)),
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

/// Runs immediately; it does not require an initialized Supabase singleton.
/// Client-backed screens are never mounted until startup is complete.
class OneSpaceBootstrap extends StatefulWidget {
  const OneSpaceBootstrap({super.key, required this.startupClock});
  final Stopwatch startupClock;

  @override
  State<OneSpaceBootstrap> createState() => _OneSpaceBootstrapState();
}

class _OneSpaceBootstrapState extends State<OneSpaceBootstrap> {
  bool _ready = false;
  bool _busy = true;
  String? _error;
  String _stage = 'Verifying your app installation…';
  bool _configurationError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PerformanceTimings.instance.record(
        'First app frame',
        widget.startupClock.elapsed,
      );
    });
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _busy = true;
      _error = null;
      _configurationError = false;
      _stage = 'Verifying your app installation…';
    });
    final clock = Stopwatch()..start();
    try {
      // No network or Auth session may start until Android confirms that this
      // installed application ID belongs to the selected backend.
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await AndroidStartupGate.verify();
      }
      // iOS equivalent: the bundle ID, URL scheme and backend must match.
      await IosBuildConfiguration.verify();
      if (mounted) {
        setState(() => _stage = 'Opening your secure session…');
      }
      await Supabase.initialize(
        url: OneSpaceEnv.supabaseUrl,
        publishableKey: OneSpaceEnv.publishableKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: SecureAuthStorage(),
        ),
      ).timeout(const Duration(seconds: 25));
      PerformanceTimings.instance.record(
        'Supabase session initialization',
        clock.elapsed,
      );
      MediaCache.instance.start();
      if (mounted) {
        setState(() {
          _ready = true;
          _busy = false;
        });
      }
    } catch (e) {
      PerformanceTimings.instance.record(
        'Session initialization failed',
        clock.elapsed,
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _configurationError = e is IosBuildConfigurationException;
          _error = _configurationError
              ? 'This iPhone build has mismatched QA/production settings and '
                    'cannot safely connect. Install a corrected OneSpace update.'
              : e is StateError
              ? e.message.toString()
              : e is TimeoutException
              ? 'Opening your saved secure session timed out. '
                    'Your saved data has not been erased. '
                    'Close and reopen OneSpace, then retry.'
              : 'OneSpace could not open its saved session. '
                    'Your saved data has not been erased. '
                    'Please check the device and network, then retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const OneSpaceApp();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF244C73)),
      ),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      OneSpaceEnv.brandMark,
                      width: 96,
                      height: 96,
                      semanticLabel: 'OneSpace logo',
                      errorBuilder: (_, __, ___) =>
                          const SpaceIcon(Icons.favorite_outline, size: 70),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tt('OneSpace'),
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text('Two of Us. One Space.'),
                    const SizedBox(height: 25),
                    if (_busy) ...[
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(_stage),
                    ],
                    if (_error != null) ...[
                      Text(tt(_error!), textAlign: TextAlign.center),
                      if (!_configurationError) ...[
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _initialize,
                          icon: const SpaceIcon(Icons.refresh),
                          label: Text(tt('Retry')),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OneSpaceApp extends StatefulWidget {
  const OneSpaceApp({super.key});
  static const localizationDelegates = const [
    GlobalMaterialLocalizations.delegate,
    sdk.GlobalMaterialLocalizations.delegate,
    sdk.GlobalCupertinoLocalizations.delegate,
    cupertino.GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    FlutterQuillLocalizations.delegate,
  ];

  @override
  State<OneSpaceApp> createState() => _OneSpaceAppState();
}

/// The whole app, including open routes and overlays, changes on the same
/// local clock tick. Calendar boundaries are local instants across DST.
class _OneSpaceAppState extends State<OneSpaceApp> with WidgetsBindingObserver {
  Timer? _boundary;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _boundary?.cancel();
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour < 6
          ? 6
          : now.hour < 18
          ? 18
          : 24,
    );
    _boundary = Timer(next.difference(now), () {
      if (!mounted) return;
      _schedule();
      OneSpaceAppearance.instance.refreshClock();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _schedule();
      setState(() {});
    }
  }

  @override
  void dispose() {
    _boundary?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: OneSpaceAppearance.instance,
      builder: (context, _) {
        final appearance = OneSpaceAppearance.instance;
        final now = DateTime.now();
        final look = appearance.lookAt(now);
        return ValueListenableBuilder<Locale?>(
          valueListenable: OneSpaceLocaleController.instance,
          builder: (context, currentLocale, child) => MaterialApp(
            title: tt('OneSpace'),
            locale: currentLocale,
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: OneSpaceApp.localizationDelegates,
            debugShowCheckedModeBanner: false,
            theme: OneSpaceTheme.build(
              palette: look.palette,
              brightness: Brightness.light,
              season: look.season,
            ),
            darkTheme: OneSpaceTheme.build(
              palette: look.palette,
              brightness: Brightness.dark,
              season: look.season,
            ),
            themeMode: appearance.modeAt(now),
            builder: (context, child) {
              OneSpacePhrases.follow(context);
              return OneSpaceCanvas(
                season: look.season,
                style: look.background,
                landscape: look.id,
                child: EditorFocusPolicy(
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            themeAnimationDuration:
                WidgetsBinding
                    .instance
                    .platformDispatcher
                    .accessibilityFeatures
                    .disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 280),
            themeAnimationCurve: Curves.easeInOutCubic,
            home: const AuthGate(signedIn: OneSpaceHome()),
          ),
        );
      },
    );
  }
}

class OneSpaceHome extends StatefulWidget {
  const OneSpaceHome({super.key});

  @override
  State<OneSpaceHome> createState() => _OneSpaceHomeState();
}

class _OneSpaceHomeState extends State<OneSpaceHome>
    with WidgetsBindingObserver {
  HomeDestination destination = HomeDestination.today;
  ConnectionSummary? _connection;
  bool _adding = false;
  int refreshToken = 0;

  /// 28 Nov 2026 (A1): Me is opened from the top bar, no longer a tab.
  bool showMe = false;
  final Set<int> visited = {0};
  final BackExitPolicy _exitPolicy = BackExitPolicy();
  static const _incomingShares = MethodChannel('onespace/incoming_share');
  bool _handlingIncomingShare = false;
  final _coordinate = GlobalKey<CoordinateHubState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _incomingShares.setMethodCallHandler((call) async {
      if (call.method == 'shareAvailable') await _takeIncomingShare();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeIncomingShare();
      if (mounted) _checkPendingDeletion();
      // D78: usage statistics (event names + times only; can be switched off in Settings).
      unawaited(UsageEvents.instance.start());
      PreferredCurrency.load();
      if (mounted) WhatsNew.maybeShow(context);
      // R61: "Voice command" from a long-press on the app icon.
      if (Voice.enabled) {
        Voice.init(() {
          if (mounted) {
            VoiceAssistant.start(
              context,
              goToday: () => navigate(HomeDestination.today),
            );
          }
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_takeIncomingShare());
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _incomingShares.setMethodCallHandler(null);
    super.dispose();
  }

  /// R59: signing in during the 7-day grace period offers to keep the account.
  Future<void> _checkPendingDeletion() async {
    try {
      final db = Supabase.instance.client;
      final me = db.auth.currentUser?.id;
      if (me == null) return;
      final row = await db
          .from('account_deletion_requests')
          .select(
            'user_id,requested_at,purge_after,cancelled_at,completed_at,processing_at',
          )
          .eq('user_id', me)
          .maybeSingle();
      if (!mounted || !AccountDataRules.pending(row)) return;
      final due = DateTime.tryParse(row!['purge_after']?.toString() ?? '')
          ?.toLocal();
      final keep = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          icon: const SpaceIcon(Icons.person_remove_outlined),
          title: Text(tt('Your account is scheduled for deletion')),
          content: Text(
            tt(
              due == null
                  ? 'Do you want to keep it?'
                  : 'It will be deleted on ${MaterialLocalizations.of(ctx).formatFullDate(due)}. Do you want to keep it?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tt('Not now')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tt('Keep my account')),
            ),
          ],
        ),
      );
      if (keep == true) {
        await db.rpc('cancel_account_deletion');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tt('Deletion cancelled. Welcome back.'))),
          );
        }
      }
    } catch (_) {
      /* never block the app on this check */
    }
  }

  Future<void> _takeIncomingShare() async {
    if (_handlingIncomingShare || !mounted) return;
    _handlingIncomingShare = true;
    try {
      // Incoming vCards always open a preview with a private default.
      final sharedContact = await PhoneContactBridge.takeSharedVcard();
      if (sharedContact != null) {
        final space = await CurrentSpaceCache.instance.get();
        if (!mounted) return;
        if (space != null) {
          open(SavedContactEditor(spaceId: space, imported: sharedContact));
        }
        return;
      }
      // Preserve iPhone shares in the App Group until a space exists.
      // This check deliberately does not change Android's share behavior.
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          await CurrentSpaceCache.instance.get() == null) {
        return;
      }
      final message = await _incomingShares.invokeMapMethod<String, dynamic>(
        'takePendingShare',
      );
      if (!mounted || message == null) return;
      // R55: photos and PDFs shared from other apps.
      if (message['fileError'] != null || message['fileBytes'] != null) {
        final file = SharedFile.fromExternal(message);
        final space = await CurrentSpaceCache.instance.get();
        if (!mounted) return;
        if (file == null || space == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tt(
                  space == null
                      ? 'Connect your shared space first.'
                      : (message['fileError']?.toString() ??
                            'OneSpace accepts photos (JPEG, PNG, WebP, HEIC) and PDFs up to 10 MB.'),
                ),
              ),
            ),
          );
          return;
        }
        open(SharedFileScreen(spaceId: space, file: file));
        return;
      }
      final data = ShareIntakeRules.fromExternal(message);
      if (!data.hasContent) return;
      open(ShareIntakeScreen(shared: data));
    } on MissingPluginException {
      // Graceful fallback for older builds without an incoming-share channel.
    } on PlatformException {
      // Invalid shares must not interrupt authentication or normal browsing.
    } finally {
      _handlingIncomingShare = false;
    }
  }

  void _handleAndroidBack() {
    if (showMe) {
      _exitPolicy.reset();
      setState(() {
        showMe = false;
        refreshToken++;
      });
      return;
    }
    if (destination != HomeDestination.today) {
      _exitPolicy.reset();
      navigate(HomeDestination.today);
      return;
    }
    if (_exitPolicy.shouldExit(DateTime.now())) {
      SystemNavigator.pop();
    } else {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: Duration(seconds: 2),
          content: Text(tt('Swipe back again to exit OneSpace')),
        ),
      );
    }
  }

  void navigate(HomeDestination next) {
    _exitPolicy.reset();
    if (next != destination || showMe) {
      UsageEvents.instance.log('tab/${next.event}');
    }
    setState(() {
      if (next == HomeDestination.today && next != destination) refreshToken++;
      destination = next;
      showMe = false;
      visited.add(next.slot);
    });
  }

  Future<void> _add() async {
    if (_adding || showMe) return;
    _adding = true;
    try {
      await showQuickAdd(context, destination: destination);
    } finally {
      _adding = false;
      if (mounted) setState(() => refreshToken++);
    }
  }

  Widget _addButton() => ValueListenableBuilder<bool?>(
    valueListenable: CurrentSpaceCache.hasSpace,
    builder: (context, hasSpace, _) => hasSpace == true
        ? CreateMark(onPressed: _add)
        : const SizedBox.shrink(),
  );

  /// The Today wordmark opens Me. Keep the same destination on return.
  void openMe() {
    _exitPolicy.reset();
    UsageEvents.instance.log('tab/me');
    setState(() {
      showMe = true;
      visited.add(4);
    });
  }

  void open(Widget screen) {
    _exitPolicy.reset();
    UsageEvents.instance.screen(screen);
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => screen))
        .then((_) {
          if (mounted) setState(() => refreshToken++);
        });
  }

  @override
  Widget build(BuildContext context) {
    final visible = showMe ? 4 : destination.slot;
    final overlay = showMe;
    final media = MediaQuery.of(context);
    final hinge = HomeFold.verticalHinge(media);
    final screen = media.size;
    final wide =
        hinge == null &&
        screen.width - media.padding.horizontal >= 720 &&
        screen.height - media.padding.vertical >= 600;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final startWidth = hinge == null
        ? 0.0
        : rtl
        ? screen.width - hinge.right - media.padding.right
        : hinge.left - media.padding.left;
    final largeText = media.textScaler.scale(16) > 22;
    final compact = screen.width < 390 || largeText;
    final wordmark = Text(
      tt('OneSpace'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Editorial',
        fontSize: compact ? 20 : 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -.8,
      ),
    );
    final selected = destination.index;
    final pages = IndexedStack(
      index: visible,
      children: [
        SharedSpaceScreen(
          refreshToken: refreshToken,
          onOpenPlans: () => open(const PlansScreen()),
          onOpenNotes: () => open(const NotesScreen()),
          onOpenCalendar: () => open(const CalendarScreen()),
          onOpenMemories: () => open(const MemoriesScreen()),
          onOpenCheckins: () => open(const CheckinsScreen()),
          onOpenLetters: () => open(const CoupleLettersScreen()),
          onOpenCoordinate: () => open(const CoordinateScreen()),
          onOpenWorld: () => open(const TripsScreen()),
          onConnectionChanged: (summary) {
            if (mounted && _connection != summary) {
              setState(() => _connection = summary);
            }
          },
        ),
        if (visited.contains(1))
          NoSpaceGate(
            onGetSpace: () => navigate(HomeDestination.today),
            child: RememberScreen(
              active: visible == HomeDestination.library.slot,
              refreshToken: refreshToken,
              onOpen: open,
            ),
          )
        else
          const SizedBox.shrink(),
        if (visited.contains(2))
          NoSpaceGate(
            onGetSpace: () => navigate(HomeDestination.today),
            child: CoordinateHub(
              key: _coordinate,
              active: visible == HomeDestination.plan.slot,
              refreshToken: refreshToken,
              onOpen: open,
            ),
          )
        else
          const SizedBox.shrink(),
        if (visited.contains(3))
          NoSpaceGate(
            onGetSpace: () => navigate(HomeDestination.today),
            child: SectionHub(summary: _connection, onOpen: open),
          )
        else
          const SizedBox.shrink(),
        if (visited.contains(4)) const MeScreen() else const SizedBox.shrink(),
      ],
    );
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleAndroidBack();
      },
      child: Scaffold(
        appBar: !overlay && destination != HomeDestination.today
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                toolbarHeight: 60,
                backgroundColor: Colors.transparent,
                leading: overlay
                    ? IconButton(
                        icon: const SpaceIcon(Icons.arrow_back),
                        onPressed: () => setState(() {
                          showMe = false;
                          refreshToken++;
                        }),
                        tooltip: tr(context, 'backHome'),
                      )
                    : null,
                titleSpacing: 0,
                title: overlay
                    ? Text(tr(context, 'meTab'))
                    : Tooltip(
                        message: tr(context, 'meTab'),
                        child: InkWell(
                          key: const Key('openMe'),
                          borderRadius: BorderRadius.circular(24),
                          onTap: openMe,
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                  ),
                                  child: ClipOval(
                                    child: Image.asset(
                                      OneSpaceEnv.brandMark,
                                      width: 38,
                                      height: 38,
                                    ),
                                  ),
                                ),
                                Flexible(child: wordmark),
                              ],
                            ),
                          ),
                        ),
                      ),
                actions: [
                  if (!overlay) ...[
                    const NotificationBell(),
                    IconButton(
                      key: const Key('globalSearch'),
                      tooltip: tt('Search our space'),
                      icon: const SpaceIcon(Icons.search_rounded),
                      onPressed: () => open(const GlobalSearchScreen()),
                    ),
                    PopupMenuButton<String>(
                      icon: const SpaceIcon(Icons.more_horiz_rounded),
                      onSelected: (v) {
                        if (v == 'voice') {
                          VoiceAssistant.start(
                            context,
                            goToday: () => navigate(HomeDestination.today),
                          );
                        }
                        if (v == 'sort') open(const ItemsToSortScreen());
                        if (v == 'me') openMe();
                        if (v == 'appearance') {
                          open(const AppearanceSettingsScreen());
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'me',
                          child: Text(tr(context, 'meTab')),
                        ),
                        PopupMenuItem(
                          value: 'appearance',
                          child: Text(tr(context, 'themeSettings')),
                        ),
                        PopupMenuItem(
                          value: 'sort',
                          child: Text(tt('Items to sort')),
                        ),
                        if (Voice.enabled)
                          PopupMenuItem(
                            value: 'voice',
                            child: Text(tt('Voice command')),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
        body: SafeArea(
          child: Row(
            children: [
              if (wide && !overlay) ...[
                NavigationRail(
                  scrollable: true,
                  selectedIndex: selected,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: _addButton(),
                  ),
                  onDestinationSelected: (i) =>
                      navigate(HomeDestination.values[i]),
                  labelType: NavigationRailLabelType.all,
                  minWidth: 88,
                  destinations: [
                    for (final tab in HomeDestination.values)
                      NavigationRailDestination(
                        icon: DestinationGlyph(tab, active: false),
                        selectedIcon: DestinationGlyph(tab, active: true),
                        label: Text(tt(tab.title)),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                key: const ValueKey('homePages'),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: hinge != null
                          ? double.infinity
                          : overlay
                          ? 760
                          : 1240,
                    ),
                    child: HomeFold(
                      startWidth: startWidth,
                      gap: hinge?.width ?? 0,
                      child: PageArrival(destination: visible, child: pages),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: overlay || wide
            ? null
            : ValueListenableBuilder<bool?>(
                valueListenable: CurrentSpaceCache.hasSpace,
                builder: (context, hasSpace, _) => HomeDock(
                  current: destination,
                  onSelect: navigate,
                  create: hasSpace == true ? _addButton() : null,
                ),
              ),
      ),
    );
  }
}
