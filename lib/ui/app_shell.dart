// The app's frame: five tabs at the bottom (Entries, Budgets, Charts,
// Recurring, Shared).
// It is also where due recurring bills are turned into entries, at start-up
// and each time the app comes back to the foreground.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import 'budgets_screen.dart';
import 'charts_screen.dart';
import 'home_screen.dart';
import 'lock_gate.dart';
import '../l10n/app_localizations.dart';
import '../services/language.dart';
import '../services/update_checker.dart';
import '../sync/auto_sync.dart';
import 'recurring_screen.dart';
import 'settings_screen.dart';
import 'shared_screen.dart';
import '../services/incoming_files.dart';
import '../sync/partner.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.db,
    required this.lock,
    required this.language,
    this.clock = appNow,
    this.updates,
    this.autoSync,
    this.incoming,
    this.partners,
  });
  final AppDatabase db;
  final LockController lock;
  final LanguageController language;

  /// Where "today" comes from; tests can pass a fixed date.
  final DateTime Function() clock;

  /// The optional daily update check; null means the real one.
  final UpdateChecker? updates;

  /// Automatic sync (6f); null means the real one.
  final AutoSync? autoSync;

  /// Update files opened from other apps; null means the real one.
  final IncomingFiles? incoming;

  /// Where the partner key lives; null means secure storage.
  final PartnerStore? partners;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  final _pages = PageController();

  Widget _settings() => SettingsButton(
    db: widget.db,
    lock: widget.lock,
    language: widget.language,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // GOAL: add due recurring entries without any background service.
    // HOW:  check when the app opens and whenever it is resumed.
    // RESULT: no extra permission needed (no alarms, no background work),
    //         and the entries are there whenever you look.
    _lifecycle = AppLifecycleListener(onResume: _onOpen, onHide: _onHide);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onOpen();
      _importOpenedFile(); // the file that started the app, if any
    });
    AutoSync.current = _auto;
    _incomingSub = _incoming.arrived.listen((_) => _importOpenedFile());
  }

  late final IncomingFiles _incoming =
      widget.incoming ?? ChannelIncomingFiles();
  StreamSubscription<void>? _incomingSub;

  // GOAL: a partner's update file tapped in WhatsApp (or any app) is
  //       imported at once (Roger, 26 Dec 2026).
  // HOW:  take the bytes Android passed in, import them exactly like a
  //       file picked in the Shared tab, show the Shared tab and say what
  //       happened. Runs only here, behind the app lock.
  // RESULT: one tap on the file, and her expenses are in.
  Future<void> _importOpenedFile() async {
    final bytes = await _incoming.take();
    if (bytes == null || !mounted) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String text;
    final link = await (widget.partners ?? PartnerStore()).read();
    if (link == null) {
      text = l.openedFileNotPaired;
    } else if (bytes.isEmpty) {
      text = l.updateUnreadable;
    } else {
      try {
        final result = await importUpdateFile(widget.db, link, bytes);
        text = l.updateImported(result.applied);
      } on UpdateFileError catch (e) {
        text = updateProblemText(l, e.problem);
      }
    }
    if (!mounted) return;
    const sharedTab = 4;
    setState(() => _tab = sharedTab);
    _pages.jumpToPage(sharedTab);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _incomingSub?.cancel();
    if (AutoSync.current == _auto) AutoSync.current = null;
    _auto.dispose();
    _pages.dispose();
    _lifecycle.dispose();
    super.dispose();
  }

  late final AutoSync _auto = widget.autoSync ?? AutoSync(db: widget.db);
  Timer? _syncTimer;

  // GOAL: automatic sync while the app is open (6f), with no background
  //       service and no new permission.
  // HOW:  when the app opens or comes back: the computer starts listening
  //       (if switched on) and the phone syncs, then again a few seconds
  //       after each change and every 15 minutes while it stays open.
  //       The phone stops all that when the app goes to the background.
  // RESULT: phone and computer stay in step without pressing "Sync now".
  Future<void> _startAutoSync() async {
    await _auto.onOpen();
    if (!mounted || _auto.setup.canHost) return;
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(autoSyncTick, (_) => _auto.syncNow());
  }

  void _onHide() {
    // Phones stop ticking in the background. The computer keeps listening
    // while minimised: that is the point of automatic sync there.
    _syncTimer?.cancel();
    _syncTimer = null;
    _auto.onHide();
  }

  late final UpdateChecker _updates = widget.updates ?? UpdateChecker();

  Future<void> _onOpen() async {
    await widget.db.ensureStarterCategories();
    await _generateDue();
    await _announceUpdate();
    await _startAutoSync();
  }

  /// If you switched automatic checks on: at most once a day, a note with
  /// a "Download" button when a newer version exists.
  Future<void> _announceUpdate() async {
    final update = await _updates.autoCheckIfDue();
    if (update == null || !mounted) return;
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.updateAvailable(update.version)),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: update.apk != null ? l.updateInstall : l.updateDownload,
          onPressed: () => update.apk != null
              ? installUpdate(context, update)
              : openReleasePage(update.pageUrl),
        ),
      ),
    );
  }

  Future<void> _generateDue() async {
    final n = await widget.db.generateDueRecurring(widget.clock());
    if (n > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).addedRecurring(n))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      // GOAL: swipe left/right to change tab (F15), keeping each tab's
      //       state (scroll position, chosen month) like before.
      // HOW:  a PageView instead of a stack of tabs; each page is wrapped in
      //       _KeepAlive so it is not rebuilt when it leaves the screen.
      //       No tab uses sideways gestures (the charts don't react to
      //       touch, lists scroll up and down), so swiping cannot clash.
      // RESULT: swipe or tap the bottom bar; both stay in step.
      body: PageView(
        controller: _pages,
        onPageChanged: (i) => setState(() => _tab = i),
        children: [
          _KeepAlive(
            HomeScreen(
              db: widget.db,
              lock: widget.lock,
              language: widget.language,
            ),
          ),
          _KeepAlive(BudgetsScreen(db: widget.db, settings: _settings())),
          _KeepAlive(ChartsScreen(db: widget.db, settings: _settings())),
          _KeepAlive(RecurringScreen(db: widget.db, settings: _settings())),
          _KeepAlive(SharedScreen(db: widget.db, settings: _settings())),
        ],
      ),
      // A larger text size in the phone's settings would break the five
      // tab names again, so the bar keeps its own size (every other
      // screen still follows the setting).
      bottomNavigationBar: MediaQuery.withNoTextScaling(
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() => _tab = i);
            _pages.jumpToPage(i);
          },
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: l.tabEntries,
            ),
            NavigationDestination(
              icon: Icon(Icons.pie_chart_outline),
              selectedIcon: Icon(Icons.pie_chart),
              label: l.tabBudgets,
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: l.tabCharts,
            ),
            NavigationDestination(
              icon: Icon(Icons.event_repeat_outlined),
              selectedIcon: Icon(Icons.event_repeat),
              label: l.tabRecurring,
            ),
            NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group),
              label: l.tabShared,
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps a tab alive while another tab is on screen.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive(this.child);
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
