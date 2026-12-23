// "Search for updates" (asked for by Roger): asks GitHub which version is the
// newest release and, if it is newer, lets you open its download page.
//
// SECURITY (see docs/SECURITY.md, threat T13):
// - The ONLY internet address the app contacts: api.github.com, over HTTPS,
//   to read one public JSON document. Nothing about you or your data is
//   sent (no device id, no version in the URL, a generic User-Agent).
// - Automatic checks are OFF unless you switch them on.
// - The reply is untrusted: size-limited, type-checked, and the download
//   link must point to this repository's releases on github.com.
// - On Android the app can download the new APK itself and hand it to
//   Android's installer (lib/services/app_installer.dart, threat T16):
//   only from this repository's release downloads, checked against the
//   size and SHA-256 that GitHub publishes for the file. Android still
//   installs it only if it is signed with the same key as the installed
//   app, and asks you first. Elsewhere, "Download" opens the browser.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

/// The version this build was made as ("0.2.0"), set by release builds
/// with --dart-define=APP_VERSION. Empty for test and development builds.
const appVersion = String.fromEnvironment('APP_VERSION');

const _owner = 'RogerCasas', _repo = 'budget-app';
final latestReleaseApi = Uri.https(
  'api.github.com',
  '/repos/$_owner/$_repo/releases/latest',
);
const releasesPagePrefix = 'https://github.com/$_owner/$_repo/releases/';

/// How often automatic checks may run.
const autoCheckEvery = Duration(days: 1);

/// What a check found.
sealed class UpdateResult {
  const UpdateResult();
}

class UpdateAvailable extends UpdateResult {
  const UpdateAvailable(this.version, this.pageUrl, {this.apk});
  final String version;
  final Uri pageUrl;

  /// The APK the app can download and install itself (Android only); null
  /// when the reply doesn't describe one we trust, and then "Download"
  /// opens [pageUrl] in the browser instead.
  final ApkAsset? apk;
}

/// A release's APK: where it is, and what it must look like when it
/// arrives.
class ApkAsset {
  const ApkAsset({required this.url, required this.sha256, required this.size});
  final Uri url;

  /// 64 lowercase hex characters, from GitHub's "digest" for the file.
  final String sha256;

  /// In bytes.
  final int size;
}

/// APKs bigger than this are refused (ours is about 120 MB).
const maxApkBytes = 300 * 1024 * 1024;

class UpToDate extends UpdateResult {
  const UpToDate(this.version);
  final String version;
}

/// GitHub answered "no release" (none yet, or the repository is private).
class NoRelease extends UpdateResult {
  const NoRelease();
}

/// No connection, timeout, or a reply we don't accept.
class CheckFailed extends UpdateResult {
  const CheckFailed();
}

/// Parses "1.2.3" or "v1.2.3" into [1, 2, 3]; null for anything else.
List<int>? parseVersion(String text) {
  final m = RegExp(r'^v?(\d{1,4})\.(\d{1,4})\.(\d{1,4})$').firstMatch(text);
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}

/// True if [a] is a higher version than [b] (compared part by part, so
/// 0.10.0 is newer than 0.9.0, unlike comparing the text).
bool isNewer(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

// GOAL: turn GitHub's reply into a result, trusting nothing in it.
// HOW:  it must be a JSON object with a version-like tag_name and an
//       html_url that is this repository's release page; anything else is
//       a failed check. A build without a version (development) treats any
//       release as newer.
//       On [android], the link is the APK file itself when
//       the release has one under this repository's downloads, so
//       "Download" starts the download instead of opening a page where you
//       have to find the file. Otherwise the release page.
// RESULT: UpdateAvailable / UpToDate / CheckFailed.
UpdateResult readRelease(
  String body,
  String currentVersion, {
  bool android = false,
}) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return const CheckFailed();
  }
  if (json is! Map<String, dynamic>) return const CheckFailed();
  final tag = json['tag_name'], url = json['html_url'];
  if (tag is! String || url is! String) return const CheckFailed();
  final latest = parseVersion(tag);
  // Dart resolves `..` while parsing, so the raw text is checked too.
  final page = Uri.tryParse(url);
  if (latest == null ||
      page == null ||
      page.toString() != url ||
      !isReleasePage(page)) {
    return const CheckFailed();
  }
  final version = latest.join('.');
  final current = parseVersion(currentVersion);
  if (current == null || isNewer(latest, current)) {
    final link = android ? _apkLink(json, version) : null;
    return UpdateAvailable(version, link?.$1 ?? page, apk: link?.$2);
  }
  return UpToDate(version);
}

/// Fetches a URL's body; tests pass a fake. Returns (status code, body).
typedef Fetch = Future<(int, String)> Function(Uri url);

// GOAL: read GitHub's "latest release" document safely.
// HOW:  dart:io's HttpClient (no extra package), HTTPS with the system's
//       certificate checks, 10-second limits, and at most 256 KB read.
// RESULT: (status, body), or an exception on network trouble.
Future<(int, String)> httpsFetch(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'budget-app';
  try {
    final req = await client.getUrl(url);
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    final res = await req.close().timeout(const Duration(seconds: 10));
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 10))) {
      bytes.addAll(chunk);
      if (bytes.length > 256 * 1024) throw const FormatException('too big');
    }
    return (res.statusCode, utf8.decode(bytes, allowMalformed: true));
  } finally {
    client.close(force: true);
  }
}

/// Remembers the "check automatically" switch and when we last checked.
class UpdateSettings {
  UpdateSettings([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _autoKey = 'updates_auto_v1', _lastKey = 'updates_last_v1';

  Future<bool> autoCheck() async {
    try {
      return await _storage.read(key: _autoKey) == 'true';
    } catch (_) {
      return false; // no secure storage (tests, broken keyring): stay off
    }
  }

  Future<void> setAutoCheck(bool on) =>
      _storage.write(key: _autoKey, value: '$on');

  Future<DateTime?> lastCheck() async {
    try {
      final v = await _storage.read(key: _lastKey);
      return v == null ? null : DateTime.tryParse(v);
    } catch (_) {
      return null;
    }
  }

  Future<void> setLastCheck(DateTime t) =>
      _storage.write(key: _lastKey, value: t.toIso8601String());
}

class UpdateChecker {
  UpdateChecker({
    Fetch? fetch,
    UpdateSettings? settings,
    this.currentVersion = appVersion,
    DateTime Function()? now,
  }) : _fetch = fetch ?? httpsFetch,
       settings = settings ?? UpdateSettings(),
       _now = now ?? DateTime.now;

  final Fetch _fetch;
  final UpdateSettings settings;
  final String currentVersion;
  final DateTime Function() _now;

  /// One check, when you press the button.
  Future<UpdateResult> check() async {
    try {
      final (status, body) = await _fetch(latestReleaseApi);
      if (status == 404) return const NoRelease();
      if (status != 200) return const CheckFailed();
      return readRelease(body, currentVersion, android: Platform.isAndroid);
    } catch (_) {
      return const CheckFailed();
    }
  }

  // GOAL: the optional automatic check, without any background service.
  // HOW:  when the app opens or comes back, check only if the switch is on
  //       and the last check is a day old. Failures stay silent.
  // RESULT: at most one request to GitHub a day, and only if you asked.
  /// Returns an update to announce, or null.
  Future<UpdateAvailable?> autoCheckIfDue() async {
    if (!await settings.autoCheck()) return null;
    final last = await settings.lastCheck();
    final now = _now();
    if (last != null && now.difference(last) < autoCheckEvery) return null;
    final result = await check();
    try {
      await settings.setLastCheck(now);
    } catch (_) {
      // Could not save the time: we just check again next time.
    }
    return result is UpdateAvailable ? result : null;
  }
}

/// True only for a page under this repository's releases.
///
/// GOAL: never open a link the reply points somewhere else.
/// HOW: check the scheme, host, port and user info, and refuse `..`, `.`,
///      encoded slashes and backslashes in the raw path, because a browser
///      may resolve those to a different page than the text suggests.
/// RESULT: only https://github.com/RogerCasas/budget-app/releases/... passes.
bool isReleasePage(Uri page) {
  final raw = page.toString();
  return raw.startsWith(releasesPagePrefix) &&
      page.scheme == 'https' &&
      page.host == 'github.com' &&
      !page.hasPort &&
      page.userInfo.isEmpty &&
      !page.pathSegments.any((s) => s == '..' || s == '.') &&
      !raw.contains('\\') &&
      !raw.toLowerCase().contains('%2f') &&
      !raw.toLowerCase().contains('%2e') &&
      !raw.toLowerCase().contains('%5c');
}

/// The direct download link of the release's APK, if the reply has one
/// that passes the same checks as the page link; null otherwise. Releases
/// name it `budget-<version>.apk` (older ones: `budget.apk`). With it, the
/// file's size and SHA-256 when GitHub gives them, so the app can download
/// and check the file itself.
(Uri, ApkAsset?)? _apkLink(Map<String, dynamic> json, String version) {
  final assets = json['assets'];
  if (assets is! List) return null;
  for (final a in assets) {
    final name = a is Map ? a['name'] : null;
    if (name != 'budget-$version.apk' && name != 'budget.apk') continue;
    final url = a['browser_download_url'];
    if (url is! String) return null;
    final link = Uri.tryParse(url);
    if (link == null ||
        link.toString() != url ||
        !isReleasePage(link) ||
        !link.path.startsWith('/RogerCasas/budget-app/releases/download/') ||
        !link.path.endsWith('/$name')) {
      return null;
    }
    final digest = a['digest'], size = a['size'];
    final hex = digest is String && digest.startsWith('sha256:')
        ? digest.substring(7)
        : null;
    final asset =
        hex != null &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(hex) &&
            size is int &&
            size > 0 &&
            size <= maxApkBytes
        ? ApkAsset(url: link, sha256: hex, size: size)
        : null;
    return (link, asset);
  }
  return null;
}

/// Opens a release page in the browser. Only this repository's pages.
Future<bool> openReleasePage(Uri page) {
  if (!isReleasePage(page)) {
    return Future.value(false);
  }
  return launchUrl(page, mode: LaunchMode.externalApplication);
}
