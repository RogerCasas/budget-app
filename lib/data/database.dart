// The app's local database: tables, default data and the queries the UI uses.
//
// We use drift (a type-safe SQLite library for Dart). We describe the tables
// as Dart classes below, and `dart run build_runner build` generates
// `database.g.dart` with the row classes and query code.

import 'package:drift/drift.dart';

import 'database.steps.dart';
import 'recurrence.dart';
import 'sync_clock.dart';

export 'recurrence.dart';
export 'sync_clock.dart' show newSyncId;

part 'database.g.dart';

/// Whether money comes in or goes out.
///
/// Stored as an integer (0 or 1) in SQLite. Never reorder these values,
/// because existing rows store the index.
enum TxKind { expense, income }

// GOAL: let two devices merge their data (schema v4, sync step 6a).
// HOW:  every synced table gets three extra columns:
//       - syncId: the row's id on EVERY device (the integer `id` is only
//         local: the phone's entry 7 and the laptop's entry 7 differ);
//       - changedAt: a hybrid-logical-clock stamp (see sync_clock.dart),
//         set on every change, so "newest wins" can be decided;
//       - deleted: deleting only sets this flag (a "tombstone"), so the
//         other device learns about the delete instead of sending the row
//         back. Every query hides deleted rows.
// RESULT: the sync code can ask "what changed since stamp X?".
mixin SyncColumns on Table {
  TextColumn get syncId => text().unique().clientDefault(newSyncId)();
  TextColumn get changedAt => text().withDefault(const Constant(''))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
}

// GOAL: describe the "categories" table (Food, Rent, Salary, ...).
// HOW:  each getter is one column; drift turns this into CREATE TABLE.
// RESULT: a `Category` row class and a `categories` table accessor.
@DataClassName('Category')
class Categories extends Table with SyncColumns {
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
class Transactions extends Table with SyncColumns {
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
class Budgets extends Table with SyncColumns {
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.cascade)();
  IntColumn get limitCents =>
      integer().check(const CustomExpression<bool>('limit_cents > 0'))();

  /// Schema v6: a budget as a share of the month's income, in hundredths
  /// of a percent (10 % = 1000). Null means a fixed budget of [limitCents].
  /// For a percentage budget, limitCents keeps the amount it was worth
  /// when saved, so a device with an older app still has a sensible limit.
  IntColumn get percentBp => integer().nullable().check(
    const CustomExpression<bool>('percent_bp BETWEEN 1 AND 10000'),
  )();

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
class RecurringRules extends Table with SyncColumns {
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

  /// Schema v5: a day rule such as "last Friday" (monthly and yearly
  /// bills). Null means the start date's day number, as before v5. Nullable
  /// so older backups and older synced rows still read.
  IntColumn get dayRule => intEnum<DayRule>().nullable()();

  /// For weekday rules: 1 = Monday ... 7 = Sunday.
  IntColumn get ruleWeekday => integer().nullable().check(
    const CustomExpression<bool>('rule_weekday BETWEEN 1 AND 7'),
  )();

  /// Schema v7: the place in "My order" (drag to reorder, leftovers).
  /// Null = not placed yet (new bills go to the end). This device's own
  /// view, like [generatedCount]: never synced and not stamped, so
  /// reordering on the phone can't overwrite an edit made on the laptop.
  IntColumn get sortPosition => integer().nullable()();
}

// GOAL: the people shared expenses are split between (step 7): you and
//       one partner.
// HOW:  syncId is the person's id, the same on all your devices and on
//       your partner's phone, so "who paid" can be stored as that id.
//       [isMe] is true for you. Synced between your own devices only;
//       your partner's app keeps its own two rows.
// RESULT: "paid by Person A" means the same person on every device.
@DataClassName('Person')
class People extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  BoolColumn get isMe => boolean().withDefault(const Constant(false))();
}

// GOAL: one expense shared with your partner (step 7, docs/SHARED_EXPENSES.md).
// HOW:  the whole amount, who paid (a person's syncId) and the payer's
//       share in hundredths of a percent (50 % = 5000, "I paid for her" =
//       0). A settlement is a payment with payerShareBp 0: the other person
//       owes it back, which cancels the debt.
//       [transactionId] links the normal entry for YOUR share, so it
//       counts in your budget. It stays on your devices: your partner
//       files the same expense under her own category.
// RESULT: the Shared screen lists these rows and computes the balance.
@DataClassName('SharedExpense')
class SharedExpenses extends Table with SyncColumns {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 60)();
  IntColumn get totalCents =>
      integer().check(const CustomExpression<bool>('total_cents > 0'))();
  DateTimeColumn get date => dateTime()();

  /// The syncId of the [People] row of whoever paid.
  TextColumn get paidBy => text().withLength(min: 1, max: 64)();

  /// The payer's own share: 0 to 10000 (= 100 %).
  IntColumn get payerShareBp => integer().check(
    const CustomExpression<bool>('payer_share_bp BETWEEN 0 AND 10000'),
  )();

  BoolColumn get isSettlement => boolean().withDefault(const Constant(false))();

  /// The category the payer chose ("Eating out"), shown next to the
  /// expense on both phones so it is easy to recognise. Only a label: on
  /// your phone your share is filed under your own category.
  /// [categoryKey] is set for starter categories, so the name shows in
  /// each phone's language; [categoryName] is the name as typed;
  /// [categoryIcon] the icon name (lib/ui/category_icons.dart).
  TextColumn get categoryKey => text().nullable().withLength(max: 30)();
  TextColumn get categoryName =>
      text().withLength(max: 40).withDefault(const Constant(''))();
  TextColumn get categoryIcon =>
      text().withLength(max: 30).withDefault(const Constant('other'))();

  /// On a deleted row: the [changedAt] of the version that was deleted.
  /// A delete only wins over the version its author saw: an edit the
  /// deleter never saw brings the expense back (Roger: "keeping beats
  /// deleting"). See applyPartnerChanges.
  TextColumn get deletedVersion => text().nullable()();

  IntColumn get transactionId => integer().nullable().references(
    Transactions,
    #id,
    onDelete: KeyAction.setNull,
  )();
}

/// The fixed id of the "Shared" starter category (step 7).
const sharedCategorySyncId = 'builtin:shared';

/// Small key/value facts about this device's database (schema v4), e.g.
/// its device id. Not synced.
@DataClassName('SyncMetaEntry')
class SyncMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// One expense category with its budget (if any) and what was spent.
class BudgetStatus {
  BudgetStatus(
    this.category,
    this.limitCents,
    this.spentCents, {
    this.percentBp,
  });
  final Category category;

  /// Null when the category has no budget. For a percentage budget, the
  /// month's amount (0 while the month has no income).
  final int? limitCents;
  final int spentCents;

  /// Set for a percentage budget: 1000 = 10 %.
  final int? percentBp;

  /// Spent as a fraction of the limit (0.85 = 85 %), or null without budget.
  double? get ratio => limitCents == null
      ? null
      : limitCents! <= 0
      ? 0
      : spentCents / limitCents!;

  BudgetLevel get level => levelFor(spentCents, limitCents);

  static BudgetLevel levelFor(int spentCents, int? limitCents) {
    // A limit of 0 is a percentage budget in a month without income yet:
    // no alerts, rather than "over budget" on the first coffee.
    if (limitCents == null ||
        limitCents <= 0 ||
        spentCents < limitCents * warnRatio) {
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

@DriftDatabase(
  tables: [
    Categories,
    Transactions,
    Budgets,
    RecurringRules,
    SyncMeta,
    People,
    SharedExpenses,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// [executor] is the connection; production passes an encrypted file
  /// (see `open_database.dart`), tests pass an in-memory database.
  ///
  /// [now] replaces the wall clock in tests, so stamps are predictable.
  AppDatabase(super.executor, {this._now});

  final DateTime Function()? _now;

  /// Bump this and add a step in [migration] whenever a table changes.
  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // GOAL: create the tables and default categories on first launch.
    // HOW:  drift calls onCreate once, when the database file is new.
    // RESULT: the user can add an expense straight away.
    onCreate: (m) async {
      await m.createAll();
      final zero = Hlc.zero(await deviceId());
      await batch(
        (b) => b.insertAll(categories, [
          // Starter categories get the same syncId on every device
          // ("builtin:groceries"), so syncing merges them instead of
          // showing Groceries twice. The oldest possible stamp means any
          // real edit of them wins.
          for (final c in defaultCategories)
            c.copyWith(
              syncId: Value('builtin:${c.builtinKey.value}'),
              changedAt: Value(zero),
            ),
        ]),
      );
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
      // GOAL: give every existing row the sync columns (see SyncColumns).
      // HOW:  SQLite cannot add a UNIQUE column without a value, so drift
      //       rebuilds each table (alterTable), filling the new columns:
      //       a random syncId (SQLite's randomblob), "builtin:<key>" for
      //       starter categories, "budget:<category syncId>" for budgets,
      //       and the oldest possible stamp, so any later edit wins.
      // RESULT: existing data is ready to sync, nothing is lost.
      from3To4: (m, schema) async {
        await m.createTable(schema.syncMeta);
        final zero = Constant<String>(Hlc.zero(await deviceId()));
        const randomId = CustomExpression<String>('lower(hex(randomblob(16)))');
        await m.alterTable(
          TableMigration(
            schema.categories,
            columnTransformer: {
              schema.categories.syncId: const CustomExpression<String>(
                "CASE WHEN builtin_key IS NOT NULL THEN 'builtin:' || "
                'builtin_key ELSE lower(hex(randomblob(16))) END',
              ),
              schema.categories.changedAt: zero,
            },
            newColumns: [
              schema.categories.syncId,
              schema.categories.changedAt,
              schema.categories.deleted,
            ],
          ),
        );
        await m.alterTable(
          TableMigration(
            schema.recurringRules,
            columnTransformer: {
              schema.recurringRules.syncId: randomId,
              schema.recurringRules.changedAt: zero,
            },
            newColumns: [
              schema.recurringRules.syncId,
              schema.recurringRules.changedAt,
              schema.recurringRules.deleted,
            ],
          ),
        );
        await m.alterTable(
          TableMigration(
            schema.transactions,
            columnTransformer: {
              schema.transactions.syncId: randomId,
              schema.transactions.changedAt: zero,
            },
            newColumns: [
              schema.transactions.syncId,
              schema.transactions.changedAt,
              schema.transactions.deleted,
            ],
          ),
        );
        await m.alterTable(
          TableMigration(
            schema.budgets,
            columnTransformer: {
              schema.budgets.syncId: const CustomExpression<String>(
                "'budget:' || (SELECT c.sync_id FROM categories c "
                'WHERE c.id = budgets.category_id)',
              ),
              schema.budgets.changedAt: zero,
            },
            newColumns: [
              schema.budgets.syncId,
              schema.budgets.changedAt,
              schema.budgets.deleted,
            ],
          ),
        );
      },
      // GOAL: recurring bills can follow a day rule ("last Friday").
      // HOW:  two new nullable columns; existing bills get NULL, which
      //       means "same day number as the first date", as before.
      // RESULT: nothing changes for existing bills.
      from4To5: (m, schema) async {
        await m.addColumn(schema.recurringRules, schema.recurringRules.dayRule);
        await m.addColumn(
          schema.recurringRules,
          schema.recurringRules.ruleWeekday,
        );
      },
      // GOAL: budgets can be a percentage of income.
      // HOW:  one new nullable column; existing budgets get NULL = fixed.
      // RESULT: existing budgets are unchanged.
      from5To6: (m, schema) async {
        await m.addColumn(schema.budgets, schema.budgets.percentBp);
      },
      // GOAL: recurring bills can be put in your own order.
      // HOW:  one new nullable column; existing bills get NULL = "not
      //       placed yet", shown by next date until you drag one.
      // RESULT: nothing changes until you use "My order".
      from6To7: (m, schema) async {
        await m.addColumn(
          schema.recurringRules,
          schema.recurringRules.sortPosition,
        );
      },
      // GOAL: shared expenses with a partner (step 7).
      // HOW:  two new, empty tables; nothing existing changes.
      // RESULT: the Shared screen starts empty.
      from7To8: (m, schema) async {
        await m.createTable(schema.people);
        await m.createTable(schema.sharedExpenses);
      },
    ),
    // SQLite does not enforce foreign keys unless asked, per connection.
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ---------------------------------------------------------------------
  // Sync stamps (step 6a)
  // ---------------------------------------------------------------------

  Future<HlcClock>? _clock;

  /// This device's id, created the first time it is needed. Raw SQL so it
  /// also works inside migrations (see fillBuiltinKeys for why).
  Future<String> deviceId() async {
    final row = await customSelect(
      "SELECT value FROM sync_meta WHERE key = 'deviceId'",
    ).getSingleOrNull();
    if (row != null) return row.read<String>('value');
    final id = newDeviceId();
    await customStatement(
      "INSERT INTO sync_meta (key, value) VALUES ('deviceId', ?)",
      [id],
    );
    return id;
  }

  /// The newest stamp in the database ('' when empty).
  Future<String> maxChangedAt() async {
    final row = await customSelect(
      'SELECT MAX(m) AS m FROM ('
      'SELECT MAX(changed_at) AS m FROM categories UNION ALL '
      'SELECT MAX(changed_at) FROM transactions UNION ALL '
      'SELECT MAX(changed_at) FROM budgets UNION ALL '
      'SELECT MAX(changed_at) FROM recurring_rules UNION ALL '
      'SELECT MAX(changed_at) FROM people UNION ALL '
      'SELECT MAX(changed_at) FROM shared_expenses)',
    ).getSingle();
    return row.read<String?>('m') ?? '';
  }

  // GOAL: one clock per database, started after the newest stored stamp.
  // HOW:  created on first use (the database must be open to read it).
  // RESULT: new stamps are always newer than anything already saved, even
  //         if the phone's clock was moved back.
  Future<HlcClock> _getClock() => _clock ??= () async {
    return HlcClock(await deviceId(), now: _now, last: await maxChangedAt());
  }();

  /// A fresh stamp for a change made on this device.
  Future<String> stamp() async => (await _getClock()).stamp();

  /// Records a stamp received from another device (sync, restore).
  Future<void> observeStamp(String s) async => (await _getClock()).observe(s);

  /// This device's wall clock (a fixed one in tests).
  DateTime wallClock() => (_now ?? DateTime.now)();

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
  // GOAL: give older installs the starter categories added later (the
  //       "Investment" category, feedback F6) without a schema change.
  // HOW:  insert each starter category with its fixed syncId
  //       ("builtin:investment") and the oldest possible stamp, and let
  //       SQLite ignore it if that syncId already exists. A category you
  //       deleted is kept as a hidden tombstone, so it is not brought back,
  //       and two devices adding it merge into one row when they sync.
  // RESULT: every device has the same starter categories; nothing you
  //       created or changed is touched.
  Future<void> ensureStarterCategories() async {
    final zero = Hlc.zero(await deviceId());
    for (final c in defaultCategories) {
      await into(categories).insert(
        c.copyWith(
          syncId: Value('builtin:${c.builtinKey.value}'),
          changedAt: Value(zero),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// Every category, on or off, for the Categories screen: expenses
  /// first, then income, each alphabetical.
  Stream<List<Category>> watchAllCategories() =>
      (select(categories)
            ..where((c) => c.deleted.equals(false))
            ..orderBy([
              (c) => OrderingTerm.asc(c.kind),
              (c) => OrderingTerm.asc(c.name),
            ]))
          .watch();

  // GOAL: let you hide categories you never use (and show them again).
  // HOW:  "off" reuses the existing `archived` flag, which the pickers
  //       already filter out, so no schema change. Like every synced write
  //       it sets a fresh `changedAt`, so the choice reaches your other
  //       devices. The last category of a kind cannot be turned off, or
  //       you could not add that kind of entry any more.
  // RESULT: true if changed, false if it was the last one left on.
  Future<bool> setCategoryEnabled(Category c, bool enabled) async {
    // Your share of your partner's expenses goes into "Shared" (step 7):
    // hidden, those entries would vanish from the pickers.
    if (!enabled && c.syncId == sharedCategorySyncId) return false;
    if (!enabled) {
      final on =
          await (select(categories)..where(
                (x) =>
                    x.kind.equalsValue(c.kind) &
                    x.archived.equals(false) &
                    x.deleted.equals(false),
              ))
              .get();
      if (on.length <= 1 && on.any((x) => x.id == c.id)) return false;
    }
    await (update(categories)..where((x) => x.id.equals(c.id))).write(
      CategoriesCompanion(
        archived: Value(!enabled),
        changedAt: Value(await stamp()),
      ),
    );
    return true;
  }

  // GOAL: create your own category (manage categories).
  // HOW:  a normal synced insert with a fresh stamp and no builtinKey, so
  //       it shows exactly the name you typed, in every language.
  // RESULT: the new category's id.
  Future<int> addCategory({
    required String name,
    required TxKind kind,
    required String iconKey,
    required int colorValue,
  }) async => into(categories).insert(
    CategoriesCompanion.insert(
      name: name.trim(),
      kind: kind,
      iconKey: iconKey,
      colorValue: colorValue,
      changedAt: Value(await stamp()),
    ),
  );

  // GOAL: rename a category or change its icon or colour.
  // HOW:  a synced write with a fresh stamp. A starter category shows a
  //       translated name through its builtinKey; if you give it another
  //       name, the key is dropped so your name shows in every language.
  //       Its syncId stays "builtin:...", so it is never added again.
  //       [renamed] says whether the name differs from the one shown.
  // RESULT: the change appears everywhere, old entries included.
  Future<void> editCategory(
    Category c, {
    required String name,
    required bool renamed,
    required String iconKey,
    required int colorValue,
  }) async {
    // "Shared" (step 7) can only be recoloured: its name and icon stay.
    final colourOnly = c.syncId == sharedCategorySyncId;
    if (colourOnly) renamed = false;
    await (update(categories)..where((x) => x.id.equals(c.id))).write(
      CategoriesCompanion(
        name: renamed ? Value(name.trim()) : const Value.absent(),
        builtinKey: renamed ? const Value(null) : const Value.absent(),
        iconKey: colourOnly ? const Value.absent() : Value(iconKey),
        colorValue: Value(colorValue),
        changedAt: Value(await stamp()),
      ),
    );
  }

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
          ..where(
            (c) =>
                c.kind.equalsValue(kind) &
                c.archived.equals(false) &
                c.deleted.equals(false),
          )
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
            transactions.deleted.equals(false) &
                transactions.date.isBiggerOrEqualValue(start) &
                transactions.date.isSmallerThanValue(end),
          )
          // Newest day first. Within a day (dates are stored without a
          // time): income before expenses (TxKind.income is stored as 1,
          // expense as 0, so descending puts income first), then the
          // largest amount first (feedback F7). The id keeps equal rows
          // in a stable order.
          ..orderBy([
            OrderingTerm.desc(transactions.date),
            OrderingTerm.desc(transactions.kind),
            OrderingTerm.desc(transactions.amountCents),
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
        transactions.deleted.equals(false) &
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
  //       safely and knows which tables to watch via `readsFrom`). For
  //       percentage budgets, the limit is computed from the month's income
  //       (see monthIncomeForBudgets).
  // RESULT: the budgets screen and the home banner rebuild after every save.
  Stream<List<BudgetStatus>> watchBudgetStatus(DateTime month) {
    final (start, end) = _monthRange(month);
    return customSelect(
      '''
      SELECT c.*, b.limit_cents AS budget_limit, b.percent_bp AS budget_pct,
        COALESCE((SELECT SUM(t.amount_cents) FROM transactions t
                  WHERE t.category_id = c.id AND t.kind = ? AND t.deleted = 0
                    AND t.date >= ? AND t.date < ?), 0) AS spent
      FROM categories c
      LEFT JOIN budgets b ON b.category_id = c.id AND b.deleted = 0
      WHERE c.kind = ? AND c.archived = 0 AND c.deleted = 0
      ORDER BY c.name
      ''',
      variables: [
        Variable.withInt(TxKind.expense.index),
        Variable.withDateTime(start),
        Variable.withDateTime(end),
        Variable.withInt(TxKind.expense.index),
      ],
      readsFrom: {categories, budgets, transactions, recurringRules},
    ).watch().asyncMap((rows) async {
      final hasPercent = rows.any(
        (r) => r.readNullable<int>('budget_pct') != null,
      );
      final income = hasPercent ? await monthIncomeForBudgets(month) : 0;
      return [
        for (final r in rows)
          _status(
            categories.map(r.data),
            r.readNullable<int>('budget_limit'),
            r.readNullable<int>('budget_pct'),
            r.read<int>('spent'),
            income,
          ),
      ];
    });
  }

  BudgetStatus _status(
    Category c,
    int? limit,
    int? percentBp,
    int spent,
    int income,
  ) {
    if (limit == null || percentBp == null) {
      return BudgetStatus(c, limit, spent);
    }
    return BudgetStatus(
      c,
      percentOf(income, percentBp),
      spent,
      percentBp: percentBp,
    );
  }

  // GOAL: the income a percentage budget is a share of.
  // HOW:  income entries already in this month, plus recurring income still
  //       due later this month (a salary on the last Friday). Without the
  //       second part, a budget would be 0 until payday.
  // RESULT: "Invest 10 %" shows its full amount from the 1st of the month.
  Future<int> monthIncomeForBudgets(DateTime month) async {
    final (start, end) = _monthRange(month);
    final booked = await customSelect(
      'SELECT COALESCE(SUM(amount_cents), 0) AS s FROM transactions '
      'WHERE kind = ? AND deleted = 0 AND date >= ? AND date < ?',
      variables: [
        Variable.withInt(TxKind.income.index),
        Variable.withDateTime(start),
        Variable.withDateTime(end),
      ],
      readsFrom: {transactions},
    ).getSingle();
    var total = booked.read<int>('s');
    final rules =
        await (select(recurringRules)..where(
              (r) =>
                  r.deleted.equals(false) & r.kind.equalsValue(TxKind.income),
            ))
            .get();
    for (final rule in rules) {
      // Entries from generatedCount on are not created yet.
      for (var n = rule.generatedCount; ; n++) {
        final d = rule.dateOf(n);
        if (!d.isBefore(end)) break;
        if (!d.isBefore(start)) total += rule.amountCents;
      }
    }
    return total;
  }

  /// Sets a category's monthly budget, or removes it when [limitCents] is
  /// null.
  ///
  /// Removing only marks the budget deleted, so the other device learns it.
  Future<void> setBudget(
    int categoryId,
    int? limitCents, {
    int? percentBp,
  }) async {
    final changedAt = await stamp();
    if (limitCents == null) {
      await (update(budgets)..where(
            (b) => b.categoryId.equals(categoryId) & b.deleted.equals(false),
          ))
          .write(
            BudgetsCompanion(
              deleted: const Value(true),
              changedAt: Value(changedAt),
            ),
          );
    } else {
      final category = await (select(
        categories,
      )..where((c) => c.id.equals(categoryId))).getSingle();
      await into(budgets).insertOnConflictUpdate(
        BudgetsCompanion.insert(
          categoryId: Value(categoryId),
          limitCents: limitCents,
          percentBp: Value(percentBp),
          // One budget per category, on every device: derive the id from
          // the category's, so two devices setting one merge into one row.
          syncId: Value('budget:${category.syncId}'),
          changedAt: Value(changedAt),
          deleted: const Value(false),
        ),
      );
    }
  }

  // ---------------------------------------------------------------------
  // Recurring bills
  // ---------------------------------------------------------------------

  Stream<List<(RecurringRule, Category)>> watchRecurring() {
    final query =
        select(recurringRules).join([
            innerJoin(
              categories,
              categories.id.equalsExp(recurringRules.categoryId),
            ),
          ])
          ..where(recurringRules.deleted.equals(false))
          ..orderBy([OrderingTerm.asc(categories.name)]);
    return query.watch().map(
      (rows) => [
        for (final r in rows)
          (r.readTable(recurringRules), r.readTable(categories)),
      ],
    );
  }

  Future<int> addRecurring(RecurringRulesCompanion rule) async =>
      into(recurringRules)
          .insert(rule.copyWith(changedAt: Value(await stamp())));

  Future<void> updateRecurring(RecurringRule rule) async =>
      update(recurringRules).replace(rule.copyWith(changedAt: await stamp()));

  // GOAL: save the order you dragged the recurring bills into.
  // HOW:  one batch that writes each bill's place (0, 1, 2, ...). Not
  //       stamped on purpose: the order is this device's own view and is
  //       never synced (see RecurringRules.sortPosition).
  // RESULT: "My order" shows them the same way next time.
  Future<void> reorderRecurring(List<int> idsInOrder) => batch((b) {
    for (final (i, id) in idsInOrder.indexed) {
      b.update(
        recurringRules,
        RecurringRulesCompanion(sortPosition: Value(i)),
        where: (r) => r.id.equals(id),
      );
    }
  });

  /// Stops the rule (marks it deleted). Entries it already created stay.
  Future<void> deleteRecurring(int id) async =>
      (update(recurringRules)..where((r) => r.id.equals(id))).write(
        RecurringRulesCompanion(
          deleted: const Value(true),
          changedAt: Value(await stamp()),
        ),
      );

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
      final rules = await (select(
        recurringRules,
      )..where((r) => r.deleted.equals(false))).get();
      for (final rule in rules) {
        var count = rule.generatedCount;
        while (true) {
          final due = rule.dateOf(count);
          if (due.isAfter(day)) break;
          // The same bill on the same day gets the same id on every device,
          // so if both the phone and the laptop create January's rent,
          // syncing merges them into one entry instead of two.
          final syncId = 'rec:${rule.syncId}:${_isoDay(due)}';
          final exists = await (select(
            transactions,
          )..where((t) => t.syncId.equals(syncId))).getSingleOrNull();
          if (exists == null) {
            await into(transactions).insert(
              TransactionsCompanion.insert(
                amountCents: rule.amountCents,
                kind: rule.kind,
                categoryId: rule.categoryId,
                date: due,
                note: Value(rule.note),
                recurringId: Value(rule.id),
                syncId: Value(syncId),
                changedAt: Value(await stamp()),
              ),
            );
            created++;
          }
          count++;
        }
        // Not stamped on purpose: the count is this device's bookkeeping.
        // The other device counts for itself, and the ids above stop
        // duplicates.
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
            transactions.deleted.equals(false) &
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
        transactions.deleted.equals(false) &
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

  Future<int> addTransaction(TransactionsCompanion entry) async =>
      into(transactions)
          .insert(entry.copyWith(changedAt: Value(await stamp())));

  Future<void> updateTransaction(Transaction entry) async =>
      update(transactions).replace(entry.copyWith(changedAt: await stamp()));

  /// Marks the entry deleted (a tombstone the other device can learn from).
  Future<void> deleteTransaction(int id) async =>
      (update(transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          deleted: const Value(true),
          changedAt: Value(await stamp()),
        ),
      );
}

/// "2027-01-31": a date as text that sorts and compares safely.
String _isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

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
  _cat('Sport', TxKind.expense, 'sport', 0xFF00BCD4, 'sport'),
  _cat('Education', TxKind.expense, 'school', 0xFF3F51B5, 'education'),
  _cat('Investment', TxKind.expense, 'coins', 0xFFFFA000, 'investment'),
  _cat('Shared', TxKind.expense, 'people', 0xFF26A69A, 'shared'),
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

extension RecurringRuleDates on RecurringRule {
  /// The date of entry number [n] of this bill (0 = the first one),
  /// following its day rule if it has one (schema v5).
  DateTime dateOf(int n) => occurrence(
    startDate,
    frequency,
    n,
    rule: dayRule,
    weekday: ruleWeekday ?? DateTime.friday,
  );
}

/// [percentBp] of [cents] (1000 = 10 %), rounded to the nearest cent.
int percentOf(int cents, int percentBp) => (cents * percentBp + 5000) ~/ 10000;
