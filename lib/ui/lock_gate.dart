// Shows a lock screen instead of the app until the user unlocks it, and
// locks again after the app has been in the background for a while.

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/app_lock.dart';

/// Shared by the gate and the settings screen.
class LockController extends ChangeNotifier {
  LockController({
    required this.authenticator,
    required this.settings,
    this.clock = DateTime.now,
  });

  final Authenticator authenticator;
  final LockSettings settings;
  final DateTime Function() clock;

  /// Text shown in Android's fingerprint dialog, in the app's language.
  /// Updated by the gate whenever the language changes.
  String reason = 'Unlock Budget';

  bool enabled = false;
  bool locked = true;
  bool loaded = false;
  DateTime? _hiddenAt;

  Future<void> load() async {
    enabled = await settings.isEnabled();
    locked = enabled; // start locked only if the lock is on
    loaded = true;
    notifyListeners();
  }

  Future<void> unlock() async {
    if (await authenticator.authenticate(reason)) {
      locked = false;
      notifyListeners();
    }
  }

  /// Turning the lock on requires one successful unlock first, so nobody
  /// locks themselves out with a phone that has no working screen lock.
  /// Returns false if it could not be turned on.
  Future<bool> setEnabled(bool on) async {
    if (on) {
      if (!await authenticator.isSupported()) return false;
      if (!await authenticator.authenticate(reason)) return false;
    }
    await settings.setEnabled(on);
    enabled = on;
    locked = false;
    notifyListeners();
    return true;
  }

  void appHidden() => _hiddenAt = clock();

  // GOAL: lock again if the app was away for longer than [relockAfter].
  // HOW:  remember when it went to the background, compare when it returns.
  //       A short trip (e.g. to the camera app for a receipt) does not lock.
  // RESULT: a phone left unlocked on a table does not expose the app.
  void appShown() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (enabled &&
        hiddenAt != null &&
        clock().difference(hiddenAt) >= relockAfter) {
      locked = true;
      notifyListeners();
    }
  }
}

class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.controller, required this.child});
  final LockController controller;
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  late final AppLifecycleListener _lifecycle;
  bool _prompting = false;

  LockController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: c.appHidden, onShow: c.appShown);
    c.addListener(_changed);
    c.load();
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    _lifecycle.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    // Show the fingerprint dialog straight away when we become locked.
    if (c.loaded && c.locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  Future<void> _unlock() async {
    if (_prompting || !c.locked) return;
    _prompting = true;
    try {
      await c.unlock();
    } finally {
      _prompting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    c.reason = AppLocalizations.of(context).unlockReason;
    if (!c.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!c.locked) return widget.child;
    // The app's screens are not even built while locked, so nothing can
    // leak through (e.g. accessibility tools reading the screen).
    return Scaffold(
      key: const Key('lockScreen'),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The logo on its white tile, so it reads in dark mode too.
            Image.asset(
              'assets/logo/app_icon.png',
              width: 96,
              height: 96,
              semanticLabel: AppLocalizations.of(context).appTitle,
            ),
            const SizedBox(height: 16),
            Text(AppLocalizations.of(context).appLocked),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('unlockButton'),
              onPressed: _unlock,
              icon: const Icon(Icons.fingerprint),
              label: Text(AppLocalizations.of(context).unlock),
            ),
          ],
        ),
      ),
    );
  }
}
