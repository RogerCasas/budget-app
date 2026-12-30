# Notes for Claude sessions working on this repo

- Personal project of the repo owner, separate from any other workspace.
- Plan: docs/ROADMAP.md. Security rules: docs/SECURITY.md (read before
  adding a dependency, permission, or anything touching storage or network).
  Its rule 7 lists the changes that need a focused security review in the
  pull request.
- The owner builds this to learn. The learning write-up (theory, every
  decision with its reasons and alternatives, walkthroughs) lives outside
  this repo, in the owner's private knowledge base. Don't add learning
  documents here. After each step, add its decisions to that write-up if
  the session can reach it; otherwise list them, with reasons and
  alternatives, in the final message to the owner so they can be added.
- Code comments explain the why. Non-trivial blocks get GOAL / HOW / RESULT.
- After changing tables in lib/data/database.dart: bump schemaVersion, run
  `dart run build_runner build`, then `dart run drift_dev make-migrations`,
  write the new `fromXToY` step in `onUpgrade`, extend
  test/drift/app/migration_test.dart, and commit all generated files.
- Sync (schema v4): every write to a synced table sets `changedAt` from
  `db.stamp()`; deleting sets `deleted = true` (never a real DELETE); every
  query filters `deleted = false`. New tables that sync use `SyncColumns`
  and must be handled in lib/data/sync_changes.dart.
- Every visible text goes in lib/l10n/app_en.arb AND app_es.arb AND
  app_ca.arb (test/language_test.dart fails otherwise); never hard-code
  text in widgets. Commit the regenerated app_localizations*.dart.
- Golden screenshots (test/golden_test.dart, Linux only): after a wanted
  visual change run `flutter test --update-goldens test/golden_test.dart`,
  look at the new images in test/goldens/ and commit them.
- Widget tests: wrap database calls made directly by the test in
  `tester.runAsync`, or they hang on the fake clock.
- Before pushing: `dart format lib test device_checks`, `flutter analyze`, `flutter test`.
