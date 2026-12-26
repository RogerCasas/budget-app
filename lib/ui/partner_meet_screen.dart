// Exchange shared expenses directly when you are together (step 7,
// transport B). One phone shows a QR code and waits; the other
// photographs it and connects. See lib/sync/partner_meet.dart.

import 'dart:async';
import 'dart:io' show SocketException;

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../l10n/app_localizations.dart';
import '../services/qr_reader.dart';
import '../sync/partner.dart';
import '../sync/partner_finder.dart';
import '../sync/partner_meet.dart';
import '../sync/sync_setup.dart' show homeAddresses;
import 'form_fields.dart';

class PartnerMeetScreen extends StatefulWidget {
  const PartnerMeetScreen({
    super.key,
    required this.db,
    required this.link,
    required this.partnerName,
    this.addresses,
    this.readMeetCode,
    this.allowLoopback = false,
    this.findAutomatically = true,
    this.store,
    this.discovery,
  });

  final AppDatabase db;
  final PartnerLink link;
  final String partnerName;

  /// This phone's addresses on the shared network; tests pass fixed ones.
  final Future<List<String>> Function()? addresses;

  /// Tests replace the camera with this.
  final Future<Object> Function()? readMeetCode;

  /// Tests only: connect over this machine's own address.
  final bool allowLoopback;

  /// Look for the partner by itself (remembered address, then the Wi-Fi)
  /// as soon as the screen opens; tests of the QR steps switch it off.
  final bool findAutomatically;

  /// Where the partner's last address is kept; null means secure storage.
  final PartnerStore? store;

  /// The Wi-Fi's service discovery; null means Android's.
  final LocalDiscovery? discovery;

  @override
  State<PartnerMeetScreen> createState() => _PartnerMeetScreenState();
}

enum _Stage { choose, hosting, connecting, done }

class _PartnerMeetScreenState extends State<PartnerMeetScreen> {
  _Stage _stage = _Stage.choose;
  MeetHost? _host;
  PartnerFinder? _finder;
  late final PartnerStore _store = widget.store ?? PartnerStore();

  @override
  void initState() {
    super.initState();
    if (widget.findAutomatically) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _find());
    }
  }

  // GOAL: no QR code when the phones have met before or share a Wi-Fi
  //       (Roger, 26 Dec 2026).
  // HOW:  start the finder at once (lib/sync/partner_finder.dart); the QR
  //       buttons stay below as the fallback, and the QR code uses the
  //       finder's own waiting port. Whichever way succeeds ends it.
  // RESULT: open the screen on both phones and wait a few seconds.
  Future<void> _find() async {
    final finder = PartnerFinder(
      db: widget.db,
      link: widget.link,
      store: _store,
      discovery: widget.discovery,
      allowLoopback: widget.allowLoopback,
    );
    _finder = finder;
    try {
      await finder.start();
    } on SocketException {
      return; // no network at all: the QR buttons say what to do
    }
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    String text;
    var ok = false;
    try {
      final received = await finder.result;
      text = '${l.meetDone(widget.partnerName)} ${l.meetReceived(received)}';
      ok = true;
    } on MeetError catch (e) {
      text = _problemText(l, e.problem);
    }
    if (!mounted) return;
    setState(() {
      _finder = null;
      _stage = ok ? _Stage.done : _Stage.choose;
      _message = text;
    });
  }

  String _problemText(AppLocalizations l, MeetProblem p) => switch (p) {
    MeetProblem.unreachable => l.meetUnreachable,
    MeetProblem.wrongPartner => l.meetWrongPhone,
    MeetProblem.unreadable => l.updateUnreadable,
    MeetProblem.newerVersion => l.updateNewer,
    MeetProblem.invalidContents => l.updateInvalid,
    MeetProblem.interrupted => l.meetInterrupted,
  };
  String? _qr;
  String? _address;
  String? _message;

  @override
  void dispose() {
    // Leaving the screen closes the door: nobody can connect any more,
    // and the phone stops announcing itself on the Wi-Fi.
    _host?.stop();
    _finder?.stop();
    super.dispose();
  }

  // GOAL: wait for the other phone, while this screen is open.
  // HOW:  find this phone's private address (Wi-Fi or its own hotspot),
  //       start the host, show the address in a QR code; when an exchange
  //       succeeds, say how many changes arrived.
  // RESULT: the QR code on screen, then "Up to date".
  Future<void> _showCode() async {
    final l = AppLocalizations.of(context);
    final found = await (widget.addresses ?? homeAddresses)();
    if (!mounted) return;
    if (found.isEmpty) {
      setState(() => _message = l.meetNoNetwork);
      return;
    }
    final me = await widget.db.me();
    // The finder already waits on a port: show that one in the code.
    final host =
        _finder?.host ??
        await MeetHost.start(
          db: widget.db,
          link: widget.link,
          allowLoopback: widget.allowLoopback,
        );
    if (!mounted || me == null) {
      await host.stop();
      return;
    }
    setState(() {
      _host = host;
      _address = found.first;
      _message = null;
      _stage = _Stage.hosting;
      _qr = MeetInvite(
        address: found.first,
        port: host.port,
        personId: me.syncId,
      ).encode();
    });
    final received = await host.done;
    final address = host.partnerAddress;
    if (address != null) await _store.rememberAddress(address);
    if (!mounted) return;
    setState(() {
      _stage = _Stage.done;
      _message =
          '${l.meetDone(widget.partnerName)} ${l.meetReceived(received)}';
    });
  }

  // GOAL: connect to the phone whose code you photograph.
  // HOW:  photo -> invite (strict format), then the exchange; every
  //       failure becomes a plain sentence, never the raw error.
  // RESULT: "Up to date", or why not.
  Future<void> _photograph() async {
    final l = AppLocalizations.of(context);
    final result =
        await (widget.readMeetCode?.call() ??
            QrPhotoReader().readAs(
              (t) =>
                  MeetInvite.tryParse(t, allowLoopback: widget.allowLoopback),
            ));
    if (!mounted || result == QrResult.cancelled) return;
    if (result is! MeetInvite) {
      setState(() => _message = l.meetNoCode);
      return;
    }
    setState(() {
      _stage = _Stage.connecting;
      _message = null;
    });
    String text;
    var ok = false;
    try {
      final received = await meetPartner(
        db: widget.db,
        link: widget.link,
        invite: result,
        allowLoopback: widget.allowLoopback,
      );
      await _store.rememberAddress(result.address);
      unawaited(_finder?.stop());
      text = '${l.meetDone(widget.partnerName)} ${l.meetReceived(received)}';
      ok = true;
    } on MeetError catch (e) {
      text = _problemText(l, e.problem);
    }
    if (!mounted) return;
    setState(() {
      _stage = ok ? _Stage.done : _Stage.choose;
      _message = text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final canPhotograph =
        widget.readMeetCode != null || QrPhotoReader.isAvailable;
    return Scaffold(
      appBar: AppBar(title: Text(l.meetTitle)),
      body: ListView(
        padding: formPadding(context),
        children: [
          if (_stage == _Stage.choose && _finder != null) ...[
            Text(
              l.meetSearching(widget.partnerName),
              key: const Key('meetSearching'),
            ),
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 32),
            Text(l.meetOrQr),
            const SizedBox(height: 16),
          ],
          if (_stage == _Stage.choose) ...[
            if (_finder == null) ...[
              Text(l.meetIntro),
              const SizedBox(height: 24),
            ],
            FilledButton.icon(
              key: const Key('meetShowCode'),
              onPressed: _showCode,
              icon: const Icon(Icons.qr_code_2),
              label: Text(l.partnerShowCode),
            ),
            if (canPhotograph) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const Key('meetPhotograph'),
                onPressed: _photograph,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l.partnerTakePhoto),
              ),
            ],
          ],
          if (_stage == _Stage.hosting) ...[
            Text(l.meetWaiting(widget.partnerName)),
            const SizedBox(height: 16),
            Center(
              // Black on white on purpose: cameras read it best.
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: QrImageView(
                  key: const Key('meetQr'),
                  data: _qr!,
                  size: 240,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                _address!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
          if (_stage == _Stage.connecting)
            const Center(child: CircularProgressIndicator()),
          if (_message != null) ...[
            const SizedBox(height: 24),
            Text(
              _message!,
              key: const Key('meetMessage'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          if (_stage == _Stage.done) ...[
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('meetClose'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.meetClose),
            ),
          ],
        ],
      ),
    );
  }
}
