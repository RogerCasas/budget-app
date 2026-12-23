// The database key is made once and never replaced (audit finding M1).

import 'package:budget_app/data/open_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? stored;
  var writes = 0;
  Future<String?> read() async => stored;
  Future<void> write(String k) async {
    stored = k;
    writes++;
  }

  setUp(() {
    stored = null;
    writes = 0;
  });

  test('a new install gets a new 64-character key, saved once', () async {
    final key = await loadOrCreateKey(
      read: read,
      write: write,
      databaseExists: false,
    );
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(stored, key);
    expect(writes, 1);
  });

  test('an existing key is returned and never rewritten', () async {
    stored = 'ab' * 32;
    final key = await loadOrCreateKey(
      read: read,
      write: write,
      databaseExists: true,
    );
    expect(key, 'ab' * 32);
    expect(writes, 0);
  });

  test(
    'data without a readable key stops, and nothing is overwritten',
    () async {
      await expectLater(
        loadOrCreateKey(read: read, write: write, databaseExists: true),
        throwsA(isA<DatabaseKeyMissing>()),
      );
      expect(writes, 0);
    },
  );
}
