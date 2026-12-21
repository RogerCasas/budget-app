// Automatic sync (roadmap step 6f), "while the app is open" (your choice).
//
// - Phone: syncs with every paired computer when the app opens or comes
//   back to the front, a few seconds after each change, and every 15
//   minutes while it stays open (to fetch the computer's changes).
// - Computer: waits for the phone whenever the app is open, not only on
//   the Sync screen. Pairing still needs the Sync screen (this listener
//   refuses every pairing request).
//
// SECURITY (docs/SECURITY.md, T10): nothing new is exposed to strangers.
// The same mutual-TLS server runs, trusting only paired certificates, on
// home addresses only. It runs only when you switch automatic sync on and
// have at least one paired device. Nothing runs while the app is closed,
// so your data is only opened after you unlocked the app.

import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/database.dart';
import 'sync_client.dart';
import 'sync_server.dart';
import 'sync_setup.dart';

/// Wait this long after the last save before syncing, so typing five
/// entries in a row sends one sync, not five.
const autoSyncDelay = Duration(seconds: 5);

/// While the phone app stays open, also ask the computer for its changes
/// this often (changes made on the computer don't wake the phone).
const autoSyncTick = Duration(minutes: 15);

/// The on/off choice, in secure storage like the other settings. Reads
/// never throw: no storage means "off".
class AutoSyncSettings {
  AutoSyncSettings([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'sync_auto_v1';

  Future<bool> isOn() async {
    try {
      return await _storage.read(key: _key) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> setOn(bool on) => _storage.write(key: _key, value: '$on');
}

class AutoSync {
  AutoSync({
    required this.db,
    SyncSetup? setup,
    AutoSyncSettings? settings,
    this.delay = autoSyncDelay,
  }) : setup = setup ?? SyncSetup(),
       settings = settings ?? AutoSyncSettings();

  final AppDatabase db;
  final SyncSetup setup;
  final AutoSyncSettings settings;

  /// How long to wait after a change (tests use a short one).
  final Duration delay;

  /// The running app's instance, so the Sync screen can pause the
  /// computer's listener while it runs its own (same port).
  static AutoSync? current;

  SyncServer? _host;
  bool _paused = false;
  bool _syncing = false;
  StreamSubscription<void>? _changes;
  Timer? _wait;

  /// Called when the app opens or comes back to the front.
  Future<void> onOpen() async {
    await startHostIfWanted();
    watchChanges();
    await syncNow();
  }

  // ---- Computer -----------------------------------------------------------

  // GOAL: let the phone reach this computer whenever the app is open.
  // HOW:  only if automatic sync is on and a device is paired, start the
  //       same TLS server the Sync screen uses, on the fixed port, with
  //       pairing always refused. A busy port (the Sync screen, or a
  //       second copy of the app) is not an error: we just don't listen.
  // RESULT: the phone's automatic syncs find the computer.
  Future<void> startHostIfWanted() async {
    if (!setup.canHost || _paused || _host != null) return;
    try {
      if (!await settings.isOn()) return;
      if ((await setup.peers.load()).isEmpty) return;
      final identity = await setup.identities.loadOrCreate(setup.deviceName);
      final server = SyncServer(
        db: db,
        identity: identity,
        peers: setup.peers,
        deviceName: setup.deviceName,
        confirmPairing: (_) async => false,
        allowLoopback: setup.allowLoopback,
        now: setup.now,
      );
      await server.start(port: setup.port);
      _host = server;
    } on SocketException {
      // Port in use: someone else is already listening.
    } catch (_) {
      // No secure storage etc.: automatic sync simply stays off.
    }
  }

  Future<void> stopHost() async {
    final h = _host;
    _host = null;
    await h?.stop();
  }

  /// The Sync screen needs the port for itself (pairing).
  Future<void> pauseHost() async {
    _paused = true;
    await stopHost();
  }

  Future<void> resumeHost() async {
    _paused = false;
    await startHostIfWanted();
  }

  /// After the setting changed: start or stop listening.
  Future<void> settingChanged() async {
    await stopHost();
    await startHostIfWanted();
  }

  // GOAL: sync soon after you save something on the phone.
  // HOW:  drift tells us whenever any table changes. Each change restarts
  //       a short wait; when the wait ends without more changes, sync
  //       (or wait again if a sync is still running). Changes a sync
  //       receives cause one more sync, which finds nothing new and
  //       writes nothing, so it stops there. (An earlier version ignored
  //       changes for a second after each sync: a quick save right after
  //       opening the app was then never sent until the next tick.)
  // RESULT: entries reach the computer seconds after you type them.
  void watchChanges() {
    if (setup.canHost || _changes != null) return;
    _changes = db.tableUpdates().listen((_) => _later());
  }

  void _later() {
    _wait?.cancel();
    _wait = Timer(delay, () {
      _wait = null;
      _syncing ? _later() : syncNow();
    });
  }

  /// How many syncs ran (tests check that syncing settles).
  int syncCount = 0;

  /// The phone app went to the background: stop waiting for changes.
  void onHide() {
    _wait?.cancel();
    _wait = null;
  }

  // ---- Phone --------------------------------------------------------------

  /// The automatic sync: only if switched on, and quiet about errors.
  Future<int?> syncNow() async {
    if (setup.canHost || !await settings.isOn()) return null;
    return (await syncAll())?.received;
  }

  // GOAL: sync with every paired computer (automatic sync, or the
  //       "Sync now" row in Settings).
  // HOW:  phones only (computers wait). One computer failing (off, other
  //       Wi-Fi) doesn't stop the others; its name is kept for the
  //       message. Nothing is lost on failure: changes are tracked, so
  //       the next sync sends them all.
  // RESULT: what happened, or null if a sync was already running.
  Future<SyncAllResult?> syncAll() async {
    if (setup.canHost || _syncing) return null;
    _syncing = true;
    syncCount++;
    try {
      final identity = await setup.identities.loadOrCreate(setup.deviceName);
      final client = SyncClient(
        db: db,
        identity: identity,
        peers: setup.peers,
        deviceName: setup.deviceName,
        allowLoopback: setup.allowLoopback,
      );
      var received = 0, synced = 0;
      final failed = <String>[];
      for (final peer in await setup.peers.load()) {
        if (peer.host == null) continue;
        try {
          received += (await client.sync(peer)).received;
          synced++;
        } catch (_) {
          failed.add(peer.name);
        }
      }
      return SyncAllResult(synced: synced, received: received, failed: failed);
    } catch (_) {
      return null;
    } finally {
      _syncing = false;
    }
  }

  Future<void> dispose() async {
    _wait?.cancel();
    await _changes?.cancel();
    _changes = null;
    await stopHost();
  }
}

class SyncAllResult {
  const SyncAllResult({
    required this.synced,
    required this.received,
    required this.failed,
  });

  /// Computers that synced, and the changes they sent us.
  final int synced, received;

  /// Names of computers that could not be reached.
  final List<String> failed;
}
