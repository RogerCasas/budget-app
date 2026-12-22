// Sync screen (step 6d): pair devices and sync over the home Wi-Fi.
//
// Two roles (see docs/LEARNING.md, step 6d):
// - a computer WAITS: while this screen is open it listens on the home
//   network, can show a pairing QR code, and asks you before trusting a
//   new device;
// - a phone CONNECTS: it pairs by a photo of that QR code (or by typing
//   the address and comparing a 6-digit code) and syncs with "Sync now".
// A computer can also connect to another computer by typed address, so a
// laptop and a desktop can sync too.
//
// SECURITY: all checks live in lib/sync (TLS with pinned certificates,
// home addresses only, one-time pairing window). This screen only asks
// the user and shows results; it never shows amounts or keys.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/database.dart';
import '../data/sync_changes.dart';
import '../l10n/app_localizations.dart';
import '../services/qr_reader.dart';
import '../sync/auto_sync.dart';
import '../sync/frames.dart';
import '../sync/identity.dart';
import '../sync/peers.dart';
import '../sync/sync_client.dart';
import '../sync/sync_server.dart';
import '../sync/sync_setup.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key, required this.db, required this.setup});
  final AppDatabase db;
  final SyncSetup setup;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  SyncSetup get _setup => widget.setup;

  DeviceIdentity? _identity;
  List<Peer> _peers = const [];
  List<String> _addresses = const [];
  SyncServer? _server;
  bool _portBusy = false;

  /// The open pairing window on a computer (QR code on screen).
  PairingSession? _pairing;
  Timer? _tick;

  /// Something is running (pairing or syncing); buttons wait.
  bool _busy = false;

  /// While pairing from the phone: the 6-digit code the computer shows
  /// too, so you can check they match before pressing "Pair" there.
  String? _waitingCode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // GOAL: get ready: our certificate, the paired devices and, on a
  //       computer, start waiting for devices.
  // HOW:  the identity is created once and kept in secure storage; the
  //       server binds the fixed port so the phone finds it again.
  // RESULT: the screen shows the address and the paired devices.
  Future<void> _load() async {
    // The app's automatic listener (6f) uses the same port: hand it over
    // while this screen is open, and take the current choice.
    final auto = AutoSync.current;
    await auto?.pauseHost();
    final autoOn = await auto?.settings.isOn();
    final identity = await _setup.identities.loadOrCreate(_setup.deviceName);
    final peers = await _setup.peers.load();
    var addresses = const <String>[];
    if (_setup.canHost) {
      addresses = await _setup.addresses();
      final server = SyncServer(
        db: widget.db,
        identity: identity,
        peers: _setup.peers,
        deviceName: _setup.deviceName,
        confirmPairing: _confirmPairing,
        allowLoopback: _setup.allowLoopback,
        now: _setup.now,
      )..onSynced = _onServerSynced;
      try {
        await server.start(port: _setup.port);
        _server = server;
      } on SocketException {
        _portBusy = true;
      }
    }
    if (!mounted) {
      await _server?.stop();
      return;
    }
    setState(() {
      _identity = identity;
      _peers = peers;
      _addresses = addresses;
      _autoOn = autoOn;
    });
  }

  /// Automatic sync on or off; null when there is no running app (tests).
  bool? _autoOn;

  // GOAL: switch automatic sync on or off (6f).
  // HOW:  save the choice; the app's automatic part reads it each time.
  //       On a computer the listener starts again when this screen
  //       closes (this screen holds the port while open).
  // RESULT: one switch under the paired devices.
  Future<void> _setAuto(bool on) async {
    final auto = AutoSync.current;
    if (auto == null) return;
    setState(() => _autoOn = on);
    try {
      await auto.settings.setOn(on);
    } catch (_) {
      // No secure storage: nothing to save the choice in.
    }
    if (on && !_setup.canHost) unawaited(auto.syncNow());
  }

  List<Widget> _autoPart(AppLocalizations l) {
    final on = _autoOn;
    if (on == null) return const [];
    return [
      SwitchListTile(
        key: const Key('autoSync'),
        secondary: const Icon(Icons.sync),
        title: Text(l.syncAutoTitle),
        subtitle: Text(_setup.canHost ? l.syncAutoComputer : l.syncAutoPhone),
        value: on,
        onChanged: _setAuto,
      ),
    ];
  }

  @override
  void dispose() {
    _tick?.cancel();
    // Leaving the screen stops this screen's listener. If automatic sync
    // is on, the app's own listener (no pairing) takes the port back.
    final auto = AutoSync.current;
    final server = _server;
    (server == null ? Future<void>.value() : server.stop()).whenComplete(
      () => auto?.resumeHost(),
    );
    super.dispose();
  }

  Future<void> _reloadPeers() async {
    final peers = await _setup.peers.load();
    if (mounted) setState(() => _peers = peers);
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String get _address => _addresses.isEmpty
      ? ''
      : '${_addresses.first} : ${_server?.port ?? _setup.port}';

  SyncClient _client() => SyncClient(
    db: widget.db,
    identity: _identity!,
    peers: _setup.peers,
    deviceName: _setup.deviceName,
    allowLoopback: _setup.allowLoopback,
  );

  // ---- Computer side ------------------------------------------------------

  void _startPairing() {
    _tick?.cancel();
    setState(() => _pairing = _server!.startPairing());
    // Redraw every second for the countdown; stop when the code expires.
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_secondsLeft <= 0) t.cancel();
      setState(() {});
    });
  }

  void _stopPairing() {
    _tick?.cancel();
    _server?.stopPairing();
    setState(() => _pairing = null);
  }

  int get _secondsLeft {
    final p = _pairing;
    if (p == null) return 0;
    final s = p.expires.difference(_setup.now()).inSeconds;
    return s < 0 ? 0 : s;
  }

  // GOAL: never trust a new device without you saying so.
  // HOW:  show its name and the 6-digit code; the phone shows the same
  //       code. A different code means someone else is in the middle.
  // RESULT: true only if you press "Pair".
  Future<bool> _confirmPairing(PairRequest request) async {
    if (!mounted) return false;
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.syncConfirmTitle(request.name)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.syncConfirmBody(request.name)),
            const SizedBox(height: 16),
            Center(child: _CodeText(request.code)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('acceptPairing'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.syncAccept),
          ),
        ],
      ),
    );
    if (!mounted) return ok ?? false;
    _stopPairing();
    if (ok ?? false) {
      _say(l.syncPaired(request.name));
      // The server saves the device right after we return; reload then.
      Future<void>.delayed(const Duration(milliseconds: 300), _reloadPeers);
    }
    return ok ?? false;
  }

  void _onServerSynced(String name, ApplyResult result) {
    if (!mounted) return;
    _say(AppLocalizations.of(context).syncReceived(name, result.applied));
    _reloadPeers();
  }

  // ---- Connecting side (phone, or a computer pairing with a computer) ----

  Future<void> _pairWithComputer() async {
    final l = AppLocalizations.of(context);
    var typed = true;
    if (_setup.canScanQr) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const Key('pairByPhoto'),
                leading: const Icon(Icons.qr_code_scanner),
                title: Text(l.syncPhoto),
                onTap: () => Navigator.pop(ctx, false),
              ),
              ListTile(
                key: const Key('pairByAddress'),
                leading: const Icon(Icons.keyboard),
                title: Text(l.syncTypeAddress),
                onTap: () => Navigator.pop(ctx, true),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      typed = choice;
    }
    if (typed) {
      await _pairByAddress();
    } else {
      await _pairByPhoto();
    }
  }

  Future<void> _pairByPhoto() async {
    final l = AppLocalizations.of(context);
    final Object result;
    try {
      result = await QrPhotoReader().read();
    } catch (_) {
      if (mounted) _say(l.syncQrNotFound);
      return;
    }
    if (!mounted || result == QrResult.cancelled) return;
    if (result is! PairingInvite) {
      _say(l.syncQrNotFound);
      return;
    }
    final invite = result;
    await _runPairing(
      () => _client().pairWithInvite(
        invite,
        showCode: (code) {
          if (mounted) setState(() => _waitingCode = code);
        },
      ),
    );
  }

  Future<void> _pairByAddress() async {
    final target = await showDialog<(String, int)>(
      context: context,
      builder: (_) => const _AddressDialog(),
    );
    if (target == null || !mounted) return;
    await _runPairing(
      () => _client().pairWithCode(target.$1, target.$2, _compareCodes),
    );
  }

  /// Typed pairing: "Does the computer show 123456?"
  Future<bool> _compareCodes(String code) async {
    if (!mounted) return false;
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.syncCompareTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.syncCompareBody),
            const SizedBox(height: 16),
            _CodeText(code),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.syncCodesDiffer),
          ),
          FilledButton(
            key: const Key('codesMatch'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.syncCodesMatch),
          ),
        ],
      ),
    );
    // Keep the code on screen while the computer asks for the OK.
    if (ok ?? false) setState(() => _waitingCode = code);
    return ok ?? false;
  }

  // GOAL: run one pairing attempt and report how it went.
  // HOW:  show a waiting line while the computer asks its user, then a
  //       message. The reason for a failure is not shown in detail: the
  //       fix is always "new code, try again".
  // RESULT: the new device appears in the list.
  Future<void> _runPairing(Future<Peer> Function() pair) async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final peer = await pair();
      if (mounted) _say(l.syncPaired(peer.name));
    } catch (_) {
      if (mounted) _say(l.syncPairFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _waitingCode = null;
        });
      }
      await _reloadPeers();
    }
  }

  Future<void> _syncNow(Peer peer) async {
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final s = await _client().sync(peer);
      if (mounted) _say(l.syncDone(peer.name, s.sent, s.received));
    } on SocketException {
      if (mounted) _say(l.syncUnreachable(peer.name));
    } on SyncProtocolError {
      if (mounted) _say(l.syncFailed);
    } catch (_) {
      if (mounted) _say(l.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _reloadPeers();
    }
  }

  // GOAL: stop trusting a device.
  // HOW:  remove it from the paired list; a computer also restarts
  //       listening, so the TLS trust list no longer has its certificate.
  // RESULT: that device can no longer connect (it has to pair again).
  Future<void> _forget(Peer peer) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.syncForgetTitle(peer.name)),
        content: Text(l.syncForgetBody(peer.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('confirmForget'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.syncForget),
          ),
        ],
      ),
    );
    if (!(ok ?? false)) return;
    await _setup.peers.forget(peer.deviceId);
    // The other device keeps its own list: remind you to forget there too.
    if (mounted) _say(l.syncForgotten(peer.name));
    final server = _server;
    if (server != null) {
      await server.stop();
      await server.start(port: _setup.port);
    }
    await _reloadPeers();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ready = _identity != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.syncTitle)),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : AbsorbPointer(
              absorbing: _busy,
              child: ListView(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_busy)
                    _Note(
                      _waitingCode == null ? l.syncWaiting : l.syncWaitingCode,
                    ),
                  if (_busy && _waitingCode != null)
                    Center(child: _CodeText(_waitingCode!)),
                  if (_setup.canHost) ..._hostPart(l),
                  ListTile(
                    key: const Key('pairWithComputer'),
                    leading: const Icon(Icons.link),
                    title: Text(l.syncPairComputer),
                    subtitle: Text(
                      _setup.canScanQr
                          ? l.syncPairComputerPhone
                          : l.syncPairComputerTyped,
                    ),
                    onTap: _pairWithComputer,
                  ),
                  _Header(l.syncDevices),
                  if (_peers.isEmpty) _Note(l.syncNoDevices),
                  for (final peer in _peers) _peerTile(l, peer),
                  ..._autoPart(l),
                ],
              ),
            ),
    );
  }

  List<Widget> _hostPart(AppLocalizations l) {
    if (_portBusy) return [_Note(l.syncPortBusy(_setup.port))];
    if (_addresses.isEmpty) return [_Note(l.syncNoAddress)];
    final pairing = _pairing;
    return [
      _Note(l.syncListening(_address)),
      if (pairing == null)
        ListTile(
          key: const Key('pairPhone'),
          leading: const Icon(Icons.qr_code_2),
          title: Text(l.syncPairPhone),
          subtitle: Text(l.syncPairPhoneSubtitle),
          onTap: _startPairing,
        )
      else
        _qrCard(l, pairing),
    ];
  }

  // GOAL: the code the phone photographs.
  // HOW:  the QR code holds our address, port, certificate fingerprint and
  //       the window's one-time secret (budgetsync://pair?...). It is
  //       drawn black on white whatever the theme: dark QR codes on a dark
  //       background are hard for cameras.
  // RESULT: a card with the code, the typed address and a countdown.
  Widget _qrCard(AppLocalizations l, PairingSession pairing) {
    final expired = _secondsLeft <= 0;
    final invite = PairingInvite(
      host: _addresses.first,
      port: _server!.port,
      fingerprint: _identity!.fingerprint,
      secret: pairing.secret,
    );
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(l.syncQrTitle, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (!expired)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: QrImageView(
                  key: const Key('pairingQr'),
                  data: invite.toUri().toString(),
                  size: 220,
                  backgroundColor: Colors.white,
                ),
              )
            else
              Text(l.syncExpired),
            const SizedBox(height: 12),
            Text(l.syncQrHelp(_address), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            if (!expired) Text(l.syncExpiresIn(_secondsLeft)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _stopPairing, child: Text(l.cancel)),
                if (expired)
                  FilledButton(
                    onPressed: _startPairing,
                    child: Text(l.syncNewCode),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _peerTile(AppLocalizations l, Peer peer) {
    final canSync = peer.host != null && peer.port != null;
    return ListTile(
      key: Key('peer_${peer.deviceId}'),
      leading: const Icon(Icons.devices),
      title: Text(peer.name),
      subtitle: Text(
        canSync ? l.syncAt('${peer.host} : ${peer.port}') : l.syncConnectsHere,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canSync)
            IconButton(
              key: Key('syncNow_${peer.deviceId}'),
              tooltip: l.syncNow,
              icon: const Icon(Icons.sync),
              onPressed: () => _syncNow(peer),
            ),
          IconButton(
            key: Key('forget_${peer.deviceId}'),
            tooltip: l.syncForget,
            icon: const Icon(Icons.link_off),
            onPressed: () => _forget(peer),
          ),
        ],
      ),
    );
  }
}

/// Asks for the computer's address and port (typed pairing).
class _AddressDialog extends StatefulWidget {
  const _AddressDialog();

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  final _form = GlobalKey<FormState>();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '$defaultSyncPort');

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.syncTypeAddress),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('hostField'),
              controller: _host,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: l.syncAddressLabel),
              // Checked again in SyncClient; here only to explain early.
              validator: (v) {
                final a = InternetAddress.tryParse((v ?? '').trim());
                return a != null && isHomeAddress(a)
                    ? null
                    : l.syncAddressInvalid;
              },
            ),
            TextFormField(
              key: const Key('portField'),
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l.syncPortLabel),
              validator: (v) {
                final p = int.tryParse((v ?? '').trim());
                return p != null && p > 0 && p < 65536
                    ? null
                    : l.syncPortInvalid;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('connectButton'),
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, (
              _host.text.trim(),
              int.parse(_port.text.trim()),
            ));
          },
          child: Text(l.syncConnect),
        ),
      ],
    );
  }
}

/// The 6-digit code, big and spaced so it is easy to compare.
class _CodeText extends StatelessWidget {
  const _CodeText(this.code);
  final String code;

  @override
  Widget build(BuildContext context) => Text(
    '${code.substring(0, 3)} ${code.substring(3)}',
    key: const Key('pairingCode'),
    style: Theme.of(context).textTheme.headlineMedium
        ?.copyWith(letterSpacing: 4),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Text(text),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
