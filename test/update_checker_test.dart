// The update check (lib/services/update_checker.dart): GitHub's reply is
// untrusted input, and checks must stay rare and opt-in.

import 'dart:convert';

import 'package:budget_app/services/update_checker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

String release(String tag, [String? url]) => jsonEncode({
  'tag_name': tag,
  'html_url':
      url ?? 'https://github.com/RogerCasas/budget-app/releases/tag/$tag',
});

/// Settings kept in memory instead of secure storage.
class MemoryUpdateSettings extends UpdateSettings {
  MemoryUpdateSettings({this.auto = false})
    : super(const FlutterSecureStorage());
  bool auto;
  DateTime? last;
  @override
  Future<bool> autoCheck() async => auto;
  @override
  Future<void> setAutoCheck(bool on) async => auto = on;
  @override
  Future<DateTime?> lastCheck() async => last;
  @override
  Future<void> setLastCheck(DateTime t) async => last = t;
}

void main() {
  test('versions compare part by part', () {
    expect(parseVersion('v1.2.3'), [1, 2, 3]);
    expect(parseVersion('0.10.0'), [0, 10, 0]);
    expect(parseVersion('1.2'), isNull);
    expect(parseVersion('v1.2.3-beta'), isNull);
    expect(isNewer([0, 10, 0], [0, 9, 9]), isTrue); // not text order
    expect(isNewer([1, 0, 0], [1, 0, 0]), isFalse);
    expect(isNewer([0, 9, 0], [1, 0, 0]), isFalse);
  });

  test(
    'the APK comes with its size and SHA-256 only when GitHub gives them',
    () {
      const base = 'https://github.com/RogerCasas/budget-app/releases';
      final url = '$base/download/v0.9.0/budget-0.9.0.apk';
      final hash = 'ab' * 32;
      ApkAsset? apk(Map<String, Object?> extra) => (readRelease(
        jsonEncode({
          'tag_name': 'v0.9.0',
          'html_url': '$base/tag/v0.9.0',
          'assets': [
            {'name': 'budget-0.9.0.apk', 'browser_download_url': url, ...extra},
          ],
        }),
        '0.8.1',
        android: true,
      ) as UpdateAvailable).apk;

      final good = apk({'digest': 'sha256:$hash', 'size': 1000})!;
      expect(good.url.toString(), url);
      expect(good.sha256, hash);
      expect(good.size, 1000);

      // Missing or odd digest or size: no one-tap install, the browser
      // download stays.
      for (final extra in <Map<String, Object?>>[
        {},
        {'digest': 'sha256:$hash'},
        {'digest': 'md5:abc', 'size': 1000},
        {'digest': 'sha256:XYZ', 'size': 1000},
        {'digest': 'sha256:${'AB' * 32}', 'size': 1000},
        {'digest': 'sha256:$hash', 'size': 0},
        {'digest': 'sha256:$hash', 'size': maxApkBytes + 1},
        {'digest': 'sha256:$hash', 'size': '1000'},
      ]) {
        expect(apk(extra), isNull, reason: '$extra');
      }
    },
  );

  test('on Android, Download points at the APK file itself', () {
    const base = 'https://github.com/RogerCasas/budget-app/releases';
    String reply(Object assets) => jsonEncode({
      'tag_name': 'v0.4.0',
      'html_url': '$base/tag/v0.4.0',
      'assets': assets,
    });
    Uri link(String body) =>
        (readRelease(body, '0.3.0', android: true) as UpdateAvailable).pageUrl;

    // Versioned name (from 0.4.2 on).
    final versioned = '$base/download/v0.4.0/budget-0.4.0.apk';
    expect(
      link(
        reply([
          {'name': 'budget-0.4.0.apk', 'browser_download_url': versioned},
        ]),
      ).toString(),
      versioned,
    );
    // Another version's file name is not this release's APK.
    expect(
      link(
        reply([
          {
            'name': 'budget-9.9.9.apk',
            'browser_download_url': '$base/download/v0.4.0/budget-9.9.9.apk',
          },
        ]),
      ).toString(),
      '$base/tag/v0.4.0',
    );
    final good = '$base/download/v0.4.0/budget.apk';
    expect(
      link(
        reply([
          {'name': 'budget-windows.zip', 'browser_download_url': '$base/x'},
          {'name': 'budget.apk', 'browser_download_url': good},
        ]),
      ).toString(),
      good,
    );
    // No APK, or an APK link we do not trust: the release page instead.
    for (final assets in [
      <Object>[],
      'nonsense',
      [
        {
          'name': 'budget.apk',
          'browser_download_url': 'https://evil.example/a.apk',
        },
      ],
      [
        {'name': 'budget.apk', 'browser_download_url': '$base/tag/v0.4.0'},
      ],
      [
        {
          'name': 'budget.apk',
          'browser_download_url': '$base/download/../../x/budget.apk',
        },
      ],
    ]) {
      expect(link(reply(assets)).toString(), '$base/tag/v0.4.0');
    }
    // Desktop (no apkName): always the page.
    final desktop = readRelease(
      reply([
        {'name': 'budget.apk', 'browser_download_url': good},
      ]),
      '0.3.0',
    );
    expect((desktop as UpdateAvailable).pageUrl.toString(), '$base/tag/v0.4.0');
  });

  test('a newer release is offered; the same one is not', () {
    final r = readRelease(release('v0.3.0'), '0.2.0');
    expect(r, isA<UpdateAvailable>());
    expect((r as UpdateAvailable).version, '0.3.0');
    expect(readRelease(release('v0.2.0'), '0.2.0'), isA<UpToDate>());
    expect(readRelease(release('v0.1.0'), '0.2.0'), isA<UpToDate>());
    // A development build (no version) is always behind a release.
    expect(readRelease(release('v0.1.0'), ''), isA<UpdateAvailable>());
  });

  test('a reply we do not trust is a failed check', () {
    expect(readRelease('not json', '0.1.0'), isA<CheckFailed>());
    expect(readRelease('[1, 2]', '0.1.0'), isA<CheckFailed>());
    expect(
      readRelease(jsonEncode({'tag_name': 3}), '0.1.0'),
      isA<CheckFailed>(),
    );
    expect(readRelease(release('latest'), '0.1.0'), isA<CheckFailed>());
    // The download link must be this repository's release page.
    for (final bad in [
      'https://evil.example/releases/tag/v9.0.0',
      'http://github.com/RogerCasas/budget-app/releases/tag/v9.0.0',
      'https://github.com/someone/else/releases/tag/v9.0.0',
      'https://github.com/RogerCasas/budget-app/releases/../../evil',
      'javascript:alert(1)',
    ]) {
      expect(
        readRelease(release('v9.0.0', bad), '0.1.0'),
        isA<CheckFailed>(),
        reason: bad,
      );
    }
  });

  test('only api.github.com is asked, and errors are handled', () async {
    final asked = <Uri>[];
    var reply = (200, release('v0.3.0'));
    final checker = UpdateChecker(
      currentVersion: '0.2.0',
      settings: MemoryUpdateSettings(),
      fetch: (url) async {
        asked.add(url);
        return reply;
      },
    );
    expect(await checker.check(), isA<UpdateAvailable>());
    expect(
      asked.single.toString(),
      'https://api.github.com/repos/RogerCasas/budget-app/releases/latest',
    );

    reply = (404, '{"message":"Not Found"}');
    expect(await checker.check(), isA<NoRelease>());
    reply = (500, '');
    expect(await checker.check(), isA<CheckFailed>());

    final offline = UpdateChecker(
      settings: MemoryUpdateSettings(),
      fetch: (_) async => throw Exception('no network'),
    );
    expect(await offline.check(), isA<CheckFailed>());
  });

  test('automatic checks: off by default, then at most once a day', () async {
    var calls = 0;
    var now = DateTime(2027, 1, 1, 9);
    final settings = MemoryUpdateSettings();
    final checker = UpdateChecker(
      currentVersion: '0.2.0',
      settings: settings,
      now: () => now,
      fetch: (_) async {
        calls++;
        return (200, release('v0.3.0'));
      },
    );
    expect(await checker.autoCheckIfDue(), isNull);
    expect(calls, 0, reason: 'switched off: GitHub is never contacted');

    settings.auto = true;
    expect((await checker.autoCheckIfDue())!.version, '0.3.0');
    now = now.add(const Duration(hours: 5));
    expect(await checker.autoCheckIfDue(), isNull);
    expect(calls, 1, reason: 'not again the same day');
    now = now.add(const Duration(hours: 20));
    expect(await checker.autoCheckIfDue(), isNotNull);
    expect(calls, 2);
  });
}
