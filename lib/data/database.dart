// The app's local database: tables, default data and the queries the UI uses.
//
// We use drift (a type-safe SQLite library for Dart). We describe the tables
// as Dart classes below, and `dart run build_runner build` generates
// `database.g.dart` with the row classes and query code.

import 'package:drift/drift.dart';

import 'database.steps.dart';
import 'recurrence.dart';

export 'recurrence.dart';

part 'database.g.dart';

/// Whether money comes in or goes out.
///
/// Stored as an integer (0 or 1) in SQLite. Never reorder these values,
/// because existing rows store the index.
enum TxKind { expense, income }

// GOAL: describe the "categories" table (Food, Rent, Salary, ...).
// HOW:  each getter is one column; drift turns this into CREATE TABLE.
// RESULT: a `Category` row class and a `categories` table accessor.
@DataClassName('Category')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();

  /// Whether this category is used for expenses or income.
  IntColumn get kind => intEnum<TxKind>()();

  /// Name of the category's icon, e.g. 'groceries'. The UI maps names to
  /// real icons in `lib/ui/category_icons.dart`. We store a name rather than
  /// an icon code so release builds can drop unused icons from the font.
  TextColumn get iconKey => text().withLength(min: 1, max: 30)();

  /// Colour as a 32-bit ARGB integer (e.g. 0xFF4CAF50).
  IntColumn get colorValue => integer()();

  /// Archived categories are hidden from pickers but kept for old records.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Set for the starter categories (e.g. 'groceries'), null for categories
  /// the user creates. The app shows built-in categories in the chosen
  /// language using this key, so "Groceries" becomes "Supermercat" in
  /// Catalan (schema v3). See lib/l10n/category_names.dart.
  TextColumn get builtinKey => text().nullable()();
}

// GOAL: describe the "transactions" table (one row per expense or income).
// HOW:  money is stored as whole cents in an integer column, never a double.
// RESULT: a `Transaction` row class and a `transactions` table accessor.
@DataClassName('Transaction')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Always positive; [kind] says whether it is money in or out.
  /// 12.34 EUR is stored as 1234. The CHECK keeps bad data out even if a
  /// bug in the UI tried to save 0 or a negative number.
  IntColumn get amountCents =>
      integer().check(const CustomExpression<bool>('amount_cents > 0'))();

  IntColumn get kind => intEnum<TxKind>()();
  IntColumn get categoryId => integer().references(Categories, #id)();

  /// The day the money was spent or received (time part is ignored).
  DateTimeColumn get date => dateTime()();

  TextColumn get note =>
      text().withLength(max: 200).withDefault(const Constant(''))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Set when this entry was created automatically by a recurring bill
  /// (schema v2). If the bill is deleted, past entries stay and this
  /// becomes null.
  IntColumn get recurringId => integer().nullable().references(
    RecurringRules,
    #id,
    onDelete: KeyAction.setNull,
  )();
}

// GOAL: a monthly spending limit per expense category (schema v2).
// HOW:  the category id is the primary key, so each category has at most one
//       budget. The same limit applies to every month.
// RESULT: "Groceries: 300 €/month" is one row.
@DataClassName('Budget')
class Budgets extends Table {
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.cascade)();
  IntColumn get limitCents =>
      integer().check(const CustomExpression<bool>('limit_cents > 0'))();

  @override
  Set<Column> get primaryKey => {categoryId};
}

// GOAL: describe a bill or income that repeats (rent, salary, Netflix...).
// HOW:  we store the first date and how many occurrences were already
//       turned into transactions. The next due date is always computed from
//       the first date, so "every 31st" stays on the last day of each month
//       instead of drifting to the 28th after February.
// RESULT: `generateDueRecurring` can create every missed entry, even after
//         weeks without opening the app.
@DataClassName('RecurringRule')
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get amountCents =>
      integer().check(const CustomExpression<bool>('amount_cents > 0'))();
  IntColumn get kind => intEnum<TxKind>()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  TextColumn get note =>
      text().withLength(max: 200).withDefault(const Constant(''))();
  IntColumn get frequency => intEnum<Frequency>()();
  DateTimeColumn get startDate => dateTime()();

  /// How many entries have been created so far.
  IntColumn get generatedCount => integer().withDefault(const Constant(0))();
}

/// One expense category with its budget (if any) and what was spent.
class BudgetStatus {
  BudgetStatus(this.category, this.limitCents, this.spentCents);
  final Category category;

  /// Null when the category has no budget.
  final int? limitCents;
  final int spentCents;

  /// Spent as a fraction of the limit (0.85 = 85 %), or null without budget.
  double? get ratio => limitCents == null ? null : spentCents / limitCents!;

  BudgetLevel get level => levelFor(spentCents, limitCents);

  static BudgetLevel levelFor(int spentCents, int? limitCents) {
    if (limitCents == null || spentCents < limitCents * warnRatio) {
      return BudgetLevel.ok;
    }
    return spentCents <= limitCents ? BudgetLevel.warning : BudgetLevel.over;
  }

  /// From this fraction on we warn (80 %).
  static const warnRatio = 0.8;
}

enum BudgetLevel { ok, warning, over }

/// A transaction joined with its category, which is what the list shows.
class TransactionWithCategory {
  TransactionWithCategory(this.transaction, this.category);
  final Transaction transaction;
  final Category category;
}

/// Spending in one category over some period, in cents.
class CategoryTotal {
  const CategoryTotal(this.category, this.cents);
  final Category category;
  final int cents;
}

/// Totals for one month, in cents.
class MonthTotals {
  const MonthTotals({
    required this.incomeCents,
    required this.expenseCents,
    this.month,
  });

  /// First day of the month these totals belong to (set by
  /// [AppDatabase.watchMonthlyTotals]).
  final DateTime? month;
  final int incomeCents;
  final int expenseCents;
  int get balanceCents => incomeCents - expenseCents;
}

@DriftDatabase(tables: [Categories, Transactions, Budgets, RecurringRules])
class AppDatabase extends _$AppDatabase {
  /// [executor] is the connection; production passes an encrypted file
  /// (see `open_database.dart`), tests pass an in-memory database.
  AppDatabase(super.executor);

  /// Bump this and add a step in [migration] whenever a table changes.
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // GOAL: create the tables and default categories on first launch.
    // HOW:  drift calls onCreate once, when the database file is new.
    // RESULT: the user can add an expense straight away.
    onCreate: (m) async {
      await m.createAll();
      await batch((b) => b.insertAll(categories, defaultCategories));
    },
    // GOAL: upgrade an existing install without losing data.
    // HOW:  `stepByStep` (generated by `drift_dev make-migrations`) runs one
    //       function per version jump, using a snapshot of the old schema so
    //       the code never sees tables it does not expect.
    // RESULT: a v1 database gains the new tables and column.
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.createTable(schema.recurringRules);
        await m.createTable(schema.budgets);
        await m.addColumn(schema.transactions, schema.transactions.recurringId);
      },
      // GOAL: let existing starter categories be translated.
      // HOW:  add the column, then tag each starter category by its original
      //       English name (names could not be edited before v3, so they
      //       still match).
      // RESULT: old installs show translated starter categories too.
      from2To3: (m, schema) async {
        await m.addColumn(schema.categories, schema.categories.builtinKey);
        await fillBuiltinKeys();
      },
    ),
    // SQLite does not enforce foreign keys unless asked, per connection.
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ---------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------

  // GOAL: let starter categories made before translations existed (or
  //       restored from an old backup) be translated too.
  // HOW:  give each untagged category whose name is exactly a starter
  //       name (in English, as they were created) its starter key. Raw SQL
  //       on purpose: it must also work inside the v2 -> v3 migration,
  //       where the generated table classes describe the newest schema.
  //       Values are bound parameters, never pasted into the SQL.
  // RESULT: "Groceries" shows as "Supermercat" in Catalan; a category the
  //       user typed themselves keeps exactly what they typed.
  Future<void> fillBuiltinKeys() async {
    for (final c in defaultCategories) {
      await customUpdate(
        'UPDATE categories SET builtin_key = ? WHERE name = ? '
        'AND builtin_key IS NULL',
        variables: [
          Variable.withString(c.builtinKey.value!),
          Variable.withString(c.name.value),
        ],
        updates: {categories},
      );
    }
  }

  /// Live list of active categories of one kind, alphabetical.
  Stream<List<Category>> watchCategories(TxKind kind) {
    return (select(categories)
          ..where((c) => c.kind.equalsValue(kind) & c.archived.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  // ---------------------------------------------------------------------
  // Transactions
  // ---------------------------------------------------------------------

  /// Half-open range [first day of month, first day of next month).
  (DateTime, DateTime) _monthRange(DateTime month) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    return (start, end);
  }

  // GOAL: give the home screen a live list of one month's transactions.
  // HOW:  join each transaction with its category, newest day first, and
  //       `.watch()` so the UI rebuilds by itself when data changes.
  // RESULT: a Stream the UI listens to with a StreamBuilder.
  Stream<List<TransactionWithCategory>> watchMonth(DateTime month) {
    final (start, end) = _monthRange(month);
    final query =
        select(transactions).join([
            innerJoin(
              categories,
              categories.id.equalsExp(transactions.categoryId),
            ),
          ])
          ..where(
            transactions.date.isBiggerOrEqualValue(start) &
                transactions.date.isSmallerThanValue(end),
          )
          ..orderBy([
            OrderingTerm.desc(transactions.date),
            OrderingTerm.desc(transactions.id),
          ]);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          TransactionWithCategory(
            r.readTable(transactions),
            r.readTable(categories),
          ),
      ],
    );
  }

  /// Live income and expense totals for one month.
  Stream<MonthTotals> watchMonthTotals(DateTime month) {
    final (start, end) = _monthRange(month);
    final sum = transactions.amountCents.sum();
    final query = selectOnly(transactions)
      ..addColumns([transactions.kind, sum])
      ..where(
        transactions.date.isBiggerOrEqualValue(start) &
            transactions.date.isSmallerThanValue(end),
      )
      ..groupBy([transactions.kind]);
    return query.watch().map((rows) {
      var income = 0, expense = 0;
      for (final r in rows) {
        final kind = TxKind.values[r.read(transactions.kind)!];
        final total = r.read(sum) ?? 0;
        if (kind == TxKind.income) {
          income = total;
        } else {
          expense = total;
        }
      }
      return MonthTotals(incomeCents: income, expenseCents: expense);
    });
  }

  // ---------------------------------------------------------------------
  // Budgets
  // ---------------------------------------------------------------------

  // GOAL: for every active expense category, its budget and the month's
  //       spending, as one live list.
  // HOW:  a hand-written SQL query (drift still binds the parameters
  //       safely and knows which tables to watch via `readsFrom`).
  // RESULT: the budgets screen and the home banner rebuild after every save.
  Stream<List<BudgetStatus>> watchBudgetStatus(DateTime month) {
    final (start, end) = _monthRange(month);
    return customSelect(
      '''
      SELECT c.*, b.limit_cents AS budget_limit,
        COALESCE((SELECT SUM(t.amount_cents) FROM transactions t
                  WHERE t.category_id = c.id AND t.kind = ?
                    AND t.date >= ? AND t.date < ?), 0) AS spent
      FROM categories c
      LEFT JOIN budgets b ON b.category_id = c.id
      WHERE c.kind = ? AND c.archived = 0
      ORDER BY c.name
      ''',
      variables: [
        Variable.withInt(TxKind.expense.index),
        Variable.withDateTime(start),
        Variable.withDateTime(end),
        Variable.withInt(TxKind.expense.index),
      ],
      readsFrom: {categories, budgets, transactions},
    ).watch().map(
      (rows) => [
        for (final r in rows)
          BudgetStatus(
            categories.map(r.data),
            r.readNullable<int>('budget_limit'),
            r.read<int>('spent'),
          ),
      ],
    );
  }

  /// Sets a category's monthly budget, or removes it when [limitCents] is
  /// null.
  Future<void> setBudget(int categoryId, int? limitCents) async {
    if (limitCents == null) {
      await (delete(
        budgets,
      )..where((b) => b.categoryId.equals(categoryId))).go();
    } else {
      await into(budgets).insertOnConflictUpdate(
        BudgetsCompanion.insert(
          categoryId: Value(categoryId),
          limitCents: limitCents,
        ),
      );
    }
  }

  // ---------------------------------------------------------------------
  // Recurring bills
  // ---------------------------------------------------------------------

  Stream<List<(RecurringRule, Category)>> watchRecurring() {
    final query = select(recurringRules).join([
      innerJoin(categories, categories.id.equalsExp(recurringRules.categoryId)),
    ])..orderBy([OrderingTerm.asc(categories.name)]);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          (r.readTable(recurringRules), r.readTable(categories)),
      ],
    );
  }

  Future<int> addRecurring(RecurringRulesCompanion rule) =>
      into(recurringRules).insert(rule);

  Future<void> updateRecurring(RecurringRule rule) =>
      update(recurringRules).replace(rule);

  /// Deletes the rule. Entries it already created stay (their link becomes
  /// null thanks to `ON DELETE SET NULL`).
  Future<void> deleteRecurring(int id) =>
      (delete(recurringRules)..where((r) => r.id.equals(id))).go();

  // GOAL: create the entries of recurring bills that are due.
  // HOW:  for each rule, while its next date is on or before [today], insert
  //       a transaction and count it. All inside one database transaction,
  //       so a crash halfway leaves nothing half-done.
  // RESULT: opening the app after a holiday adds every missed rent payment.
  /// Returns how many entries were created.
  Future<int> generateDueRecurring(DateTime today) {
    final day = DateTime(today.year, today.month, today.day);
    return transaction(() async {
      var created = 0;
      for (final rule in await select(recurringRules).get()) {
        var count = rule.generatedCount;
        while (true) {
          final due = occurrence(rule.startDate, rule.frequency, count);
          if (due.isAfter(day)) break;
          await into(transactions).insert(
            TransactionsCompanion.insert(
              amountCents: rule.amountCents,
              kind: rule.kind,
              categoryId: rule.categoryId,
              date: due,
              note: Value(rule.note),
              recurringId: Value(rule.id),
            ),
          );
          count++;
          created++;
        }
        if (count != rule.generatedCount) {
          await (update(recurringRules)..where((r) => r.id.equals(rule.id)))
              .write(RecurringRulesCompanion(generatedCount: Value(count)));
        }
      }
      return created;
    });
  }

  // ---------------------------------------------------------------------
  // Charts
  // ---------------------------------------------------------------------

  // GOAL: how much was spent per category in one month, biggest first.
  // HOW:  join transactions with categories, keep this month's expenses,
  //       GROUP BY category and SUM the amounts. Archived categories are
  //       included, because money spent there is still money spent.
  // RESULT: the data for the donut chart and its legend.
  Stream<List<CategoryTotal>> watchSpendingByCategory(DateTime month) {
    final (start, end) = _monthRange(month);
    final sum = transactions.amountCents.sum();
    final query =
        select(transactions).join([
            innerJoin(
              categories,
              categories.id.equalsExp(transactions.categoryId),
            ),
          ])
          ..addColumns([sum])
          ..where(
            transactions.kind.equalsValue(TxKind.expense) &
                transactions.date.isBiggerOrEqualValue(start) &
                transactions.date.isSmallerThanValue(end),
          )
          ..groupBy([categories.id])
          ..orderBy([OrderingTerm.desc(sum)]);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          CategoryTotal(r.readTable(categories), r.read(sum) ?? 0),
      ],
    );
  }

  // GOAL: income and expense totals for each of the [count] months ending
  //       with [lastMonth], oldest first, including months with nothing.
  // HOW:  read the amounts in that date range and add them up per month in
  //       Dart. Doing it in Dart (not SQL `strftime`) keeps month borders in
  //       the phone's local time zone, exactly like the rest of the app.
  //       A person's data is a few thousand rows, so this is instant.
  // RESULT: the data for the income vs expenses bar chart.
  Stream<List<MonthTotals>> watchMonthlyTotals(DateTime lastMonth, int count) {
    final first = DateTime(lastMonth.year, lastMonth.month - count + 1);
    final end = DateTime(lastMonth.year, lastMonth.month + 1);
    final query = selectOnly(transactions)
      ..addColumns([
        transactions.kind,
        transactions.amountCents,
        transactions.date,
      ])
      ..where(
        transactions.date.isBiggerOrEqualValue(first) &
            transactions.date.isSmallerThanValue(end),
      );
    return query.watch().map((rows) {
      final income = List.filled(count, 0);
      final expense = List.filled(count, 0);
      for (final r in rows) {
        final d = r.read(transactions.date)!;
        final i = (d.year - first.year) * 12 + d.month - first.month;
        final cents = r.read(transactions.amountCents)!;
        if (TxKind.values[r.read(transactions.kind)!] == TxKind.income) {
          income[i] += cents;
        } else {
          expense[i] += cents;
        }
      }
      return [
        for (var i = 0; i < count; i++)
          MonthTotals(
            month: DateTime(first.year, first.month + i),
            incomeCents: income[i],
            expenseCents: expense[i],
          ),
      ];
    });
  }

  Future<int> addTransaction(TransactionsCompanion entry) =>
      into(transactions).insert(entry);

  Future<void> updateTransaction(Transaction entry) =>
      update(transactions).replace(entry);

  Future<void> deleteTransaction(int id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();
}

/// Starter categories, inserted once when the database is created.
final defaultCategories = <CategoriesCompanion>[
  _cat('Groceries', TxKind.expense, 'groceries', 0xFF4CAF50, 'groceries'),
  _cat('Eating out', TxKind.expense, 'restaurant', 0xFFFF9800, 'eatingOut'),
  _cat('Housing', TxKind.expense, 'home', 0xFF795548, 'housing'),
  _cat('Bills & utilities', TxKind.expense, 'bolt', 0xFF607D8B, 'bills'),
  _cat('Transport', TxKind.expense, 'car', 0xFF2196F3, 'transport'),
  _cat('Health', TxKind.expense, 'health', 0xFFF44336, 'health'),
  _cat('Shopping', TxKind.expense, 'shopping', 0xFF9C27B0, 'shopping'),
  _cat('Leisure', TxKind.expense, 'leisure', 0xFFE91E63, 'leisure'),
  _cat('Education', TxKind.expense, 'school', 0xFF3F51B5, 'education'),
  _cat('Other', TxKind.expense, 'other', 0xFF9E9E9E, 'other'),
  _cat('Salary', TxKind.income, 'work', 0xFF009688, 'salary'),
  _cat('Other income', TxKind.income, 'savings', 0xFF8BC34A, 'otherIncome'),
];

CategoriesCompanion _cat(
  String name,
  TxKind kind,
  String icon,
  int color,
  String builtinKey,
) => CategoriesCompanion.insert(
  name: name,
  kind: kind,
  iconKey: icon,
  colorValue: color,
  builtinKey: Value(builtinKey),
);
