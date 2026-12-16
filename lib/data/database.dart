// The app's local database: tables, default data and the queries the UI uses.
//
// We use drift (a type-safe SQLite library for Dart). We describe the tables
// as Dart classes below, and `dart run build_runner build` generates
// `database.g.dart` with the row classes and query code.

import 'package:drift/drift.dart';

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
}

/// A transaction joined with its category, which is what the list shows.
class TransactionWithCategory {
  TransactionWithCategory(this.transaction, this.category);
  final Transaction transaction;
  final Category category;
}

/// Totals for one month, in cents.
class MonthTotals {
  const MonthTotals({required this.incomeCents, required this.expenseCents});
  final int incomeCents;
  final int expenseCents;
  int get balanceCents => incomeCents - expenseCents;
}

@DriftDatabase(tables: [Categories, Transactions])
class AppDatabase extends _$AppDatabase {
  /// [executor] is the connection; production passes an encrypted file
  /// (see `open_database.dart`), tests pass an in-memory database.
  AppDatabase(super.executor);

  /// Bump this and add a step in [migration] whenever a table changes.
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // GOAL: create the tables and default categories on first launch.
    // HOW:  drift calls onCreate once, when the database file is new.
    // RESULT: the user can add an expense straight away.
    onCreate: (m) async {
      await m.createAll();
      await batch((b) => b.insertAll(categories, defaultCategories));
    },
    // SQLite does not enforce foreign keys unless asked, per connection.
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ---------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------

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

  Future<int> addTransaction(TransactionsCompanion entry) =>
      into(transactions).insert(entry);

  Future<void> updateTransaction(Transaction entry) =>
      update(transactions).replace(entry);

  Future<void> deleteTransaction(int id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();
}

/// Starter categories, inserted once when the database is created.
final defaultCategories = <CategoriesCompanion>[
  _cat('Groceries', TxKind.expense, 'groceries', 0xFF4CAF50),
  _cat('Eating out', TxKind.expense, 'restaurant', 0xFFFF9800),
  _cat('Housing', TxKind.expense, 'home', 0xFF795548),
  _cat('Bills & utilities', TxKind.expense, 'bolt', 0xFF607D8B),
  _cat('Transport', TxKind.expense, 'car', 0xFF2196F3),
  _cat('Health', TxKind.expense, 'health', 0xFFF44336),
  _cat('Shopping', TxKind.expense, 'shopping', 0xFF9C27B0),
  _cat('Leisure', TxKind.expense, 'leisure', 0xFFE91E63),
  _cat('Education', TxKind.expense, 'school', 0xFF3F51B5),
  _cat('Other', TxKind.expense, 'other', 0xFF9E9E9E),
  _cat('Salary', TxKind.income, 'work', 0xFF009688),
  _cat('Other income', TxKind.income, 'savings', 0xFF8BC34A),
];

CategoriesCompanion _cat(String name, TxKind kind, String icon, int color) =>
    CategoriesCompanion.insert(
      name: name,
      kind: kind,
      iconKey: icon,
      colorValue: color,
    );
