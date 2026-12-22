// The Shared tab (step 7): expenses shared with your partner, who owes
// whom, and "Settle up". Pairing and sending updates come in part 3.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/shared_expenses.dart';
import '../l10n/app_localizations.dart';
import '../l10n/category_names.dart';
import '../util/money.dart';
import 'category_icons.dart';
import 'transaction_form.dart';

class SharedScreen extends StatelessWidget {
  const SharedScreen({super.key, required this.db, this.settings});
  final AppDatabase db;

  /// The settings button for the app bar (as on the other tabs).
  final Widget? settings;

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
      date: DateUtils.dateOnly(DateTime.now()),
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
    return Scaffold(
      appBar: AppBar(title: Text(l.tabShared), actions: [?settings]),
      body: StreamBuilder<List<Person>>(
        stream: db.watchPeople(),
        builder: (context, peopleSnap) {
          final people = peopleSnap.data;
          if (people == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final me = people.where((p) => p.isMe).firstOrNull;
          final partner = people.where((p) => !p.isMe).firstOrNull;
          if (me == null || partner == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.noPartnerYet, textAlign: TextAlign.center),
              ),
            );
          }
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
        },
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
