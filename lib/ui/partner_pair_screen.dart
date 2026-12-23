// Pair with your partner (step 7), in person and without any network:
// 1. type your name and show your QR code;
// 2. take a photo of your partner's code (they do the same with yours);
// 3. both phones show a 6-digit code: if they match, confirm.
// See lib/sync/partner.dart for the cryptography.

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../l10n/app_localizations.dart';
import '../services/qr_reader.dart';
import '../sync/partner.dart';
import 'form_fields.dart';

class PartnerPairScreen extends StatefulWidget {
  const PartnerPairScreen({
    super.key,
    required this.db,
    required this.store,
    this.reader,
    this.readPartnerCode,
  });

  final AppDatabase db;
  final PartnerStore store;

  /// Reads QR codes from a photo; null means the real one (phones only).
  final QrPhotoReader? reader;

  /// Tests replace the camera with this.
  final Future<Object> Function()? readPartnerCode;

  @override
  State<PartnerPairScreen> createState() => _PartnerPairScreenState();
}

class _PartnerPairScreenState extends State<PartnerPairScreen> {
  final _name = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String? _myInvite;
  PartnerInvite? _partner;
  String? _code;
  bool _busy = false;

  bool get _canPhotograph =>
      widget.readPartnerCode != null || QrPhotoReader.isAvailable;

  @override
  void initState() {
    super.initState();
    widget.db.me().then((me) {
      if (me != null && mounted && _name.text.isEmpty) _name.text = me.name;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  // GOAL: show this phone's QR code.
  // HOW:  your person row (with your name) and the key pair kept for
  //       pairing make the invite; the QR code shows it.
  // RESULT: your partner can photograph it.
  Future<void> _showCode() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final me = await widget.db.ensureMe(_name.text.trim());
    final (_, public) = await widget.store.pendingKeyPair();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _myInvite = PartnerInvite(
        personId: me.syncId,
        name: me.name,
        publicKey: public,
      ).encode();
    });
  }

  // GOAL: read the partner's code and work out the 6-digit check.
  // HOW:  photo -> invite (strict format); our own code is refused.
  // RESULT: the screen asks you to compare the codes.
  Future<void> _photograph() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result =
        await (widget.readPartnerCode?.call() ??
            (widget.reader ?? QrPhotoReader()).readAs(PartnerInvite.tryParse));
    if (!mounted || result == QrResult.cancelled) return;
    if (result is! PartnerInvite) {
      messenger.showSnackBar(SnackBar(content: Text(l.partnerNoCode)));
      return;
    }
    final me = await widget.db.me();
    if (result.personId == me?.syncId) {
      messenger.showSnackBar(SnackBar(content: Text(l.partnerSelf)));
      return;
    }
    final (_, public) = await widget.store.pendingKeyPair();
    final code = await partnerCode(public, result.publicKey);
    if (!mounted) return;
    setState(() {
      _partner = result;
      _code = code;
    });
  }

  Future<void> _confirm() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    await completePartnerPairing(
      db: widget.db,
      store: widget.store,
      partner: _partner!,
      myName: _name.text.trim(),
    );
    messenger.showSnackBar(
      SnackBar(content: Text(l.partnerPaired(_partner!.name))),
    );
    navigator.pop();
  }

  // GOAL: this phone's QR code, with a line saying what it is for.
  // HOW:  black on white on purpose: cameras read it best.
  // RESULT: shown before AND after you photograph your partner's code.
  List<Widget> _myCode(AppLocalizations l) => [
    Text(l.partnerLetPhoto),
    const SizedBox(height: 16),
    Center(
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: QrImageView(
          key: const Key('myPartnerQr'),
          data: _myInvite!,
          size: 240,
          backgroundColor: Colors.white,
        ),
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final code = _code;
    return Scaffold(
      appBar: AppBar(title: Text(l.pairPartner)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: formPadding(context),
          children: [
            if (!_canPhotograph) ...[
              Text(l.partnerPhoneOnly),
            ] else if (code != null) ...[
              Text(
                l.partnerCompare(
                  _partner!.name,
                  '${code.substring(0, 3)} ${code.substring(3)}',
                ),
                key: const Key('partnerCode'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('codesMatch'),
                onPressed: _busy ? null : _confirm,
                child: Text(l.partnerCodesMatch),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => setState(() {
                  _partner = null;
                  _code = null;
                }),
                child: Text(l.cancel),
              ),
              // Your code stays on screen after you photographed theirs,
              // so your partner can still photograph it: the order doesn't
              // matter, and nobody has to start again.
              if (_myInvite != null) ...[
                const SizedBox(height: 24),
                ..._myCode(l),
              ],
            ] else ...[
              TextFormField(
                key: const Key('myName'),
                controller: _name,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l.partnerYourName,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? l.categoryNameEmpty
                    : null,
              ),
              const SizedBox(height: 8),
              if (_myInvite == null)
                FilledButton(
                  key: const Key('showMyCode'),
                  onPressed: _busy ? null : _showCode,
                  child: Text(l.partnerShowCode),
                )
              else ...[
                ..._myCode(l),
              ],
              const SizedBox(height: 24),
              FilledButton.tonalIcon(
                key: const Key('photographPartner'),
                onPressed: _myInvite == null ? null : _photograph,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l.partnerTakePhoto),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
