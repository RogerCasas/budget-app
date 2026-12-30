// The Shared tab (step 7): expenses shared with your partner, who owes
// whom, "Settle up", pairing, and sending / importing update files.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../services/shared_files.dart';
import '../sync/partner.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'partner_meet_screen.dart';
import 'partner_pair_screen.dart';
import 'transaction_form.dart';

class SharedScreen extends StatefulWidget {
  const SharedScreen({
    super.key,
    required this.db,
    this.settings,
    this.store,
    this.files,
    this.readPartnerCode,
  });
  final AppDatabase db;

  /// The settings button for the app bar (as on the other tabs).
  final Widget? settings;

  /// Where the partner key lives; null means secure storage.
  final PartnerStore? store;

  /// Share sheet and file dialogs; tests pass a fake.
  final SharedFiles? files;

  /// Tests replace the camera with this (see PartnerPairScreen).
  final Future<Object> Function()? readPartnerCode;

  @override
  State<SharedScreen> createState() => _SharedScreenState();
}

class _SharedScreenState extends State<SharedScreen> {
  AppDatabase get db => widget.db;
  late final PartnerStore _store = widget.store ?? PartnerStore();
  late final SharedFiles _files = widget.files ?? SharedFiles();

  /// This device's partner link: null on a device that wasn't paired
  /// (your laptop sees the shared expenses through sync, but can't send).
  PartnerLink? _link;

  @override
  void initState() {
    super.initState();
    _loadLink();
  }

  Future<void> _loadLink() async {
    PartnerLink? link;
    try {
      link = await _store.read();
    } on Exception {
      // Secure storage unavailable: behave as "not paired on this device"
      // (no send / import) rather than breaking the whole tab.
      link = null;
    }
    if (mounted) setState(() => _link = link);
  }

  Future<void> _pair() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerPairScreen(
          db: db,
          store: _store,
          readPartnerCode: widget.readPartnerCode,
        ),
      ),
    );
    await _loadLink();
  }

  // GOAL: send your partner everything shared, as one encrypted file.
  // HOW:  build the file (lib/sync/partner.dart), then the share sheet.
  // RESULT: your partner gets a .bshare file in WhatsApp (or anywhere).
  Future<void> _send() async {
    final link = _link;
    if (link == null) return;
    final bytes = await buildUpdateFile(db, link);
    final sent = await _files.send(bytes, SharedFiles.fileName(appNow()));
    if (sent && mounted && !_isPhone(context)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).updateSaved)),
      );
    }
  }

  bool _isPhone(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.android ||
      Theme.of(context).platform == TargetPlatform.iOS;

  // GOAL: merge an update file from your partner.
  // HOW:  pick the file, decrypt and check it, merge; say what happened
  //       in plain words (never the raw error).
  // RESULT: the list and the balance update by themselves.
  Future<void> _import() async {
    final link = _link;
    if (link == null) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String text;
    try {
      final bytes = await _files.pick();
      if (bytes == null) return;
      final result = await importUpdateFile(db, link, bytes);
      text = l.updateImported(result.applied);
    } on UpdateFileError catch (e) {
      text = updateProblemText(l, e.problem);
    }
    // A new result replaces the last one instead of queueing behind it.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // GOAL: exchange updates directly when you are together (transport B).
  // HOW:  a screen of its own, so the waiting phone stops listening the
  //       moment you leave it.
  // RESULT: both phones have the same shared expenses.
  Future<void> _meet(Person partner) async {
    final link = _link;
    if (link == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PartnerMeetScreen(db: db, link: link, partnerName: partner.name),
      ),
    );
  }

  Future<void> _unpair(Person partner) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l.unpairQuestion(partner.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('confirmUnpair'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.unpairPartner),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _store.clear();
    await db.removePartner();
    await _loadLink();
  }

  // GOAL: record a payment that brings the balance back to zero.
  // HOW:  whoever owes pays the whole balance, stored as a payment "all
  //       for the other person" (payer's share 0 %), after asking.
  // RESULT: the balance shows "All square"; nothing goes into a budget.
  Future<void> _settleUp(
    BuildContext context,
    int balance,
    Person me,
    Person partner,
  ) async {
    final l = AppLocalizations.of(context);
    final amount = formatCents(balance.abs());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.settleUp),
        content: Text(
          balance < 0
              ? l.settleYouPay(partner.name, amount)
              : l.settleTheyPay(partner.name, amount),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('confirmSettle'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.settleUp),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await db.addShared(
      title: l.settleUp,
      totalCents: balance.abs(),
      date: DateUtils.dateOnly(appNow()),
      paidBy: balance < 0 ? me.syncId : partner.syncId,
      payerShareBp: 0,
      isSettlement: true,
    );
  }

  void _open(BuildContext context, SharedExpense e) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransactionForm(db: db, existingShared: e),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<Person>>(
      stream: db.watchPeople(),
      builder: (context, peopleSnap) {
        final people = peopleSnap.data;
        final me = people?.where((p) => p.isMe).firstOrNull;
        final partner = people?.where((p) => !p.isMe).firstOrNull;
        final paired = me != null && partner != null;
        return Scaffold(
          appBar: AppBar(
            title: Text(l.tabShared),
            actions: [
              if (paired && _link != null) ...[
                IconButton(
                  key: const Key('sendUpdate'),
                  tooltip: l.sendUpdate,
                  icon: const Icon(Icons.send_outlined),
                  onPressed: _send,
                ),
                IconButton(
                  key: const Key('importUpdate'),
                  tooltip: l.importUpdate,
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: _import,
                ),
              ],
              ?widget.settings,
              if (paired)
                PopupMenuButton<void>(
                  key: const Key('sharedMenu'),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      key: const Key('unpair'),
                      onTap: () => _unpair(partner),
                      child: Text(l.unpairPartner),
                    ),
                  ],
                ),
            ],
          ),
          body: people == null
              ? const Center(child: CircularProgressIndicator())
              : !paired
              ? _NoPartner(onPair: _pair)
              : _body(context, me, partner),
        );
      },
    );
  }

  Widget _body(BuildContext context, Person me, Person partner) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<SharedExpense>>(
      stream: db.watchShared(),
      builder: (context, snap) {
        final list = snap.data ?? const <SharedExpense>[];
        final balance = sharedBalanceCents(list, me.syncId);
        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            _BalanceCard(
              balance: balance,
              partner: partner,
              onSettle: balance == 0
                  ? null
                  : () => _settleUp(context, balance, me, partner),
            ),
            // GOAL: make clear how a shared expense reaches the partner
            //       (Roger, 26 Dec 2026: he added one and found no way to
            //       get it onto her phone).
            // HOW:  one card that says it in a sentence, with the two ways
            //       side by side: together on the same Wi-Fi, or a file
            //       sent with any app; and the way to read her file.
            // RESULT: nobody has to find the small icons in the bar.
            if (_link != null)
              Card(
                key: const Key('exchangeCard'),
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l.exchangeExplain(partner.name)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('meetPartner'),
                        onPressed: () => _meet(partner),
                        icon: const Icon(Icons.wifi_tethering),
                        label: Text(l.meetTitle),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('sendUpdateButton'),
                        onPressed: _send,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(l.sendAsFile),
                      ),
                      TextButton.icon(
                        key: const Key('importUpdateButton'),
                        onPressed: _import,
                        icon: const Icon(Icons.file_download_outlined),
                        label: Text(l.importFile(partner.name)),
                      ),
                    ],
                  ),
                ),
              ),
            if (_link == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(l.partnerLinkElsewhere),
              ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.noSharedYet, textAlign: TextAlign.center),
              ),
            for (final e in list)
              _SharedTile(
                expense: e,
                me: me,
                partner: partner,
                onTap: () => _open(context, e),
              ),
          ],
        );
      },
    );
  }
}

/// Before pairing: what sharing is, and the button to pair.
class _NoPartner extends StatelessWidget {
  const _NoPartner({required this.onPair});
  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.noPartnerYet, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('pairPartner'),
              onPressed: onPair,
              icon: const Icon(Icons.qr_code_2),
              label: Text(l.pairPartner),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.partner,
    required this.onSettle,
  });
  final int balance;
  final Person partner;
  final VoidCallback? onSettle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final amount = formatCents(balance.abs());
    final text = balance == 0
        ? l.allSquare
        : balance > 0
        ? l.owesYou(partner.name, amount)
        : l.youOwe(partner.name, amount);
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                key: const Key('sharedBalance'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton.tonal(
              key: const Key('settleUp'),
              onPressed: onSettle,
              child: Text(l.settleUp),
            ),
          ],
        ),
      ),
    );
  }
}

class _SharedTile extends StatelessWidget {
  const _SharedTile({
    required this.expense,
    required this.me,
    required this.partner,
    required this.onTap,
  });
  final SharedExpense expense;
  final Person me;
  final Person partner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final e = expense;
    final payer = e.paidBy == me.syncId
        ? l.paidByYou
        : l.paidByName(partner.name);
    // The payer's category, as a label (in this phone's language when it
    // is a starter category).
    final category = e.isSettlement
        ? null
        : categoryLabel(l, e.categoryKey, e.categoryName);
    return ListTile(
      key: Key('shared_${e.syncId}'),
      leading: Icon(
        e.isSettlement ? Icons.handshake_outlined : iconFor(e.categoryIcon),
      ),
      title: Text(e.title),
      subtitle: Text(
        [
          DateFormat.MMMd().format(e.date),
          payer,
          if (category != null && category.isNotEmpty) category,
        ].join(' · '),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(formatCents(e.totalCents)),
          if (!e.isSettlement)
            Text(
              l.yourPart(formatCents(myShareCents(e, me.syncId))),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// What to say when an update file is refused (never the raw error).
String updateProblemText(AppLocalizations l, UpdateProblem p) => switch (p) {
  UpdateProblem.unreadable => l.updateUnreadable,
  UpdateProblem.newerVersion => l.updateNewer,
  UpdateProblem.invalidContents => l.updateInvalid,
  UpdateProblem.tooBig => l.updateTooBig,
};
