import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/saved_reads.dart';
import '../../core/current_space_cache.dart';
import '../calendar/calendar_rules.dart';
import 'experience.dart';

typedef OverviewData = Map<String, dynamic>;

/// Both hubs use the existing invoker-only, row-filtered summary. Request it
/// only for the visible hub. A failed preview must never hide module access.
class HomeOverview extends StatefulWidget {
  const HomeOverview({
    super.key,
    required this.active,
    required this.refreshToken,
    required this.title,
    required this.preview,
    required this.tools,
    required this.cover,
  });
  final Widget cover;
  final bool active;
  final int refreshToken;
  final String title;
  final Widget Function(OverviewData) preview;
  final Widget Function(OverviewData?) tools;

  @override
  State<HomeOverview> createState() => _HomeOverviewState();
}

class _HomeOverviewState extends State<HomeOverview>
    with WidgetsBindingObserver {
  int _request = 0;
  OverviewData? _data;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pairing = PairingWatch(_startOver);
    if (widget.active) unawaited(SavedReads.open(_load));
  }

  @override
  void didUpdateWidget(covariant HomeOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _request++;
    } else if (!oldWidget.active ||
        oldWidget.refreshToken != widget.refreshToken) {
      _reset();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reset();
  }

  late final PairingWatch _pairing;

  /// Refreshes behind what is on screen (D232).
  void _reset() {
    _request++;
    if (!mounted || !widget.active) return;
    setState(() => _failed = false);
    _load();
  }

  /// A partner joined or left: nothing of before may stay on screen.
  void _startOver() {
    _data = null;
    _reset();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pairing.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser?.id;
    bool valid() =>
        mounted &&
        widget.active &&
        request == _request &&
        user != null &&
        client.auth.currentUser?.id == user;
    try {
      final space = await CurrentSpaceCache.instance.get();
      if (!valid() || space == null) return;
      final raw = await client
          .rpc(
            'get_remember_overview',
            params: {'p_today': CalendarRules.sqlDate(DateTime.now())},
          )
          .timeout(const Duration(seconds: 15));
      if (!valid()) return;
      if (raw is! Map) throw const FormatException();
      setState(() {
        _data = Map<String, dynamic>.from(raw);
        _failed = false;
      });
    } catch (_) {
      if (SavedReads.showing) return;
      if (valid()) {
        setState(() {
          _failed = _data == null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 104),
      children: [
        HomeHeading(widget.title),
        HomePanes(
          lead: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              widget.cover,
              const SizedBox(height: 20),
              _failed
                  ? HomeAction(
                      icon: Icons.refresh,
                      title: tt('Retry'),
                      detail: tt('Could not load the preview.'),
                      onTap: _reset,
                    )
                  : _data == null
                  ? const LinearProgressIndicator()
                  : widget.preview(_data!),
            ],
          ),
          support: widget.tools(_data),
        ),
      ],
    ),
  );
}
