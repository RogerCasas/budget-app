# Notes for Claude sessions working on this repo

- Personal project of the repo owner, separate from any other workspace.
- Plan: docs/ROADMAP.md. Security rules: docs/SECURITY.md (read before
  adding a dependency, permission, or anything touching storage or network).
- Keep docs/LEARNING.md updated: every decision with its reasons and the
  alternatives considered, written simply. The owner builds this to learn.
- Code comments explain the why. Non-trivial blocks get GOAL / HOW / RESULT.
- After changing tables in lib/data/database.dart: bump schemaVersion, add a
  migration, run `dart run build_runner build`, commit the generated file.
- Before pushing: `dart format lib test`, `flutter analyze`, `flutter test`.
