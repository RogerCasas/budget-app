// One-tap updates on Android (asked for by Roger, after seeing Grayjay do
// it): download the new APK, check it, and hand it to Android's installer.
//
// SECURITY (docs/SECURITY.md, threat T16):
// - Needs REQUEST_INSTALL_PACKAGES. Android still asks you once to allow
//   "Install unknown apps" for Budget, and asks again before every
//   install. It installs the file only if it is signed with the same key
//   as the installed app (T8), so a fake file can't replace the app.
// - Downloads only from this repository's release downloads on
//   github.com, following redirects only to GitHub's own download hosts,
//   over HTTPS with the system's certificate checks.
// - The file must have exactly the size and SHA-256 that GitHub's reply
//   gave for it, or it is deleted and nothing is installed.
// - The file lives in the app's private cache and is deleted once
//   Android has copied it (or the check failed).

import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'update_checker.dart';

/// Where a download may come from or be redirected to.
const allowedDownloadHosts = {
  'github.com',
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
};

enum InstallProblem {
  /// No connection, a refused redirect, or the server said no.
  download,

  /// The file isn't the one GitHub described (size or SHA-256).
  checksum,

  /// Android's installer couldn't take the file.
  failed,
}

class InstallError implements Exception {
  const InstallError(this.problem);
  final InstallProblem problem;
  @override
  String toString() => 'InstallError($problem)';
}

/// What happened when you pressed "Update".
enum InstallOutcome {
  /// Android's own "Do you want to update this app?" screen is showing.
  started,

  /// You first need to allow Budget to install apps; Android's settings
  /// page for it is open.
  needsPermission,
}

/// Opens a URL for reading; tests pass a fake. Returns the response.
typedef OpenUrl = Future<HttpClientResponse> Function(Uri url);

/// The Android side (MainActivity.kt); tests pass a fake.
abstract class InstallerPlatform {
  Future<bool> canInstall();
  Future<void> openInstallSettings();
  Future<void> install(String path);

  /// Android's own install progress (0 to 1) after you confirm.
  Stream<double> get installing;

  /// The installer's final answer when Budget is still running to hear
  /// it: cancelled, blocked or failed (see [InstallResult]).
  Stream<InstallResult> get results;

  /// Asks for the notification permission (Android 13+) if missing;
  /// doesn't wait for the answer.
  Future<void> askNotifications();

  /// Shows or updates the update notification (UpdateNotification.kt).
  Future<void> notify(UpdateNote note);

  /// Removes the update notification.
  Future<void> cancelNotification();
}

/// What the update notification shows; texts come translated from Dart.
class UpdateNote {
  const UpdateNote({
    required this.channel,
    required this.title,
    this.text,
    this.progress,
    this.error = false,
  });

  /// The notification category's name in Android's settings.
  final String channel;
  final String title;
  final String? text;

  /// 0 to 1 for a bar, below 0 for a moving bar, null for a final message.
  final double? progress;
  final bool error;
}

/// Why Android didn't install an update (PackageInstaller.STATUS_*).
enum InstallResult {
  /// You pressed Cancel on Android's question.
  cancelled,

  /// Android or a protection setting refused it (STATUS_FAILURE_BLOCKED),
  /// for example Samsung's Auto Blocker.
  blocked,

  /// Not enough free space (STATUS_FAILURE_STORAGE).
  storage,

  /// Any other failure (damaged file, conflict, timeout…).
  failed;

  static InstallResult fromStatus(int status) => switch (status) {
    3 => cancelled, // STATUS_FAILURE_ABORTED
    2 => blocked, // STATUS_FAILURE_BLOCKED
    6 => storage, // STATUS_FAILURE_STORAGE
    _ => failed,
  };
}

class _ChannelPlatform implements InstallerPlatform {
  static const _channel = MethodChannel('budget/installer');
  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;
  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');
  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});

  // GOAL: show "Installing…" between your OK and Android closing Budget.
  // HOW:  MainActivity watches the install session and calls
  //       'installing' with the progress; one stream passes it on.
  // RESULT: the update dialog can show a bar instead of a frozen screen.
  static final StreamController<double> _installing =
      StreamController<double>.broadcast(onListen: _listen);
  static final StreamController<InstallResult> _results =
      StreamController<InstallResult>.broadcast(onListen: _listen);
  static void _listen() => _channel.setMethodCallHandler((call) async {
    final v = call.arguments;
    if (call.method == 'installing' && v is double) _installing.add(v);
    // 0 is success, which Budget never hears (Android has stopped it).
    if (call.method == 'installResult' && v is int && v != 0) {
      _results.add(InstallResult.fromStatus(v));
    }
  });
  @override
  Stream<double> get installing => _installing.stream;
  @override
  Stream<InstallResult> get results => _results.stream;
  @override
  Future<void> askNotifications() =>
      _channel.invokeMethod<void>('askNotifications');
  @override
  Future<void> notify(UpdateNote n) => _channel.invokeMethod<void>('notify', {
    'channel': n.channel,
    'title': n.title,
    'text': n.text,
    'progress': n.progress,
    'error': n.error,
  });
  @override
  Future<void> cancelNotification() =>
      _channel.invokeMethod<void>('cancelNotification');
}

class AppInstaller {
  AppInstaller({
    OpenUrl? open,
    InstallerPlatform? platform,
    Future<Directory> Function()? cacheDir,
  }) : _open = open ?? _httpsOpen,
       _platform = platform ?? _ChannelPlatform(),
       _cacheDir = cacheDir ?? getTemporaryDirectory;

  final OpenUrl _open;
  final InstallerPlatform _platform;
  final Future<Directory> Function() _cacheDir;

  /// Android's install progress after you confirm (see [InstallerPlatform]).
  Stream<double> get installing => _platform.installing;

  /// Android's final answer if the update didn't happen.
  Stream<InstallResult> get results => _platform.results;

  /// The phone notification that follows the update (see
  /// [InstallerPlatform.notify]). Never fails the update: a missing
  /// notification is not worth an error.
  Future<void> askNotifications() => _quiet(_platform.askNotifications);
  Future<void> notify(UpdateNote note) => _quiet(() => _platform.notify(note));
  Future<void> cancelNotification() => _quiet(_platform.cancelNotification);

  static Future<void> _quiet(Future<void> Function() f) async {
    try {
      await f();
    } on PlatformException {
      // ignore: the dialog in the app still says everything
    } on MissingPluginException {
      // ignore: not Android
    }
  }

  // GOAL: from "Update" to Android's install screen.
  // HOW:  1. without permission to install, open Android's page to allow
  //          it, and stop (you press Update again after);
  //       2. download the APK into the private cache, checking it;
  //       3. give it to Android's installer, which asks you to confirm.
  // RESULT: started / needsPermission, or an InstallError saying why not.
  Future<InstallOutcome> update(
    ApkAsset apk, {
    void Function(double done)? progress,
  }) async {
    if (!await _platform.canInstall()) {
      await _platform.openInstallSettings();
      return InstallOutcome.needsPermission;
    }
    final dir = Directory('${(await _cacheDir()).path}/updates');
    await dir.create(recursive: true);
    final file = File('${dir.path}/budget-update.apk');
    try {
      await download(apk, file, progress: progress);
      // Checked: the dialog now says the file is going to Android.
      progress?.call(1);
      try {
        await _platform.install(file.path);
      } on PlatformException {
        throw const InstallError(InstallProblem.failed);
      }
      return InstallOutcome.started;
    } finally {
      // Android copies the file into its own session; ours can go.
      if (await file.exists()) await file.delete();
    }
  }

  // GOAL: the exact file GitHub described, or nothing.
  // HOW:  follow at most 5 redirects by hand, each one HTTPS and to one of
  //       GitHub's download hosts; write the body to [file] while
  //       computing its SHA-256 and counting bytes (stop past the expected
  //       size); compare both at the end.
  // RESULT: [file] holds the checked APK, or an InstallError (and no file).
  Future<void> download(
    ApkAsset apk,
    File file, {
    void Function(double done)? progress,
  }) async {
    var url = apk.url;
    HttpClientResponse? res;
    try {
      for (var hop = 0; ; hop++) {
        if (url.scheme != 'https' ||
            !allowedDownloadHosts.contains(url.host) ||
            url.hasPort ||
            url.userInfo.isNotEmpty) {
          throw const InstallError(InstallProblem.download);
        }
        res = await _open(url);
        if (res.isRedirect && hop < 5) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await res.drain<void>().catchError((_) {});
          final next = location == null ? null : Uri.tryParse(location);
          if (next == null) throw const InstallError(InstallProblem.download);
          url = url.resolveUri(next);
          continue;
        }
        if (res.statusCode != 200) {
          throw const InstallError(InstallProblem.download);
        }
        break;
      }
    } on IOException {
      throw const InstallError(InstallProblem.download);
    } on TimeoutException {
      throw const InstallError(InstallProblem.download);
    }

    final sink = Sha256().toSync().newHashSink();
    final out = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in res.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (received > apk.size) {
          throw const InstallError(InstallProblem.checksum);
        }
        sink.add(chunk);
        out.add(chunk);
        progress?.call(received / apk.size);
      }
      await out.close();
    } on IOException {
      await out.close();
      await _deleteQuietly(file);
      throw const InstallError(InstallProblem.download);
    } on TimeoutException {
      await out.close();
      await _deleteQuietly(file);
      throw const InstallError(InstallProblem.download);
    } on InstallError {
      await out.close();
      await _deleteQuietly(file);
      rethrow;
    }
    sink.close();
    final hex = sink
        .hashSync()
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    if (received != apk.size || hex != apk.sha256) {
      await _deleteQuietly(file);
      throw const InstallError(InstallProblem.checksum);
    }
  }
}

Future<void> _deleteQuietly(File f) async {
  try {
    if (await f.exists()) await f.delete();
  } on FileSystemException {
    // Already gone, or the cache was cleared.
  }
}

// GOAL: open one URL without following redirects (we check each one).
// HOW:  dart:io's HttpClient, 10-second connection limit, a generic
//       User-Agent, nothing about you sent.
// RESULT: the response, whose body the caller reads.
Future<HttpClientResponse> _httpsOpen(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'budget-app';
  final req = await client.getUrl(url);
  req.followRedirects = false;
  final res = await req.close().timeout(const Duration(seconds: 15));
  // The client closes itself once the body has been read.
  client.close();
  return res;
}
