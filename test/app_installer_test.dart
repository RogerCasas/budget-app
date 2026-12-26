// Tests for one-tap updates (T16): the download is checked (hosts,
// redirects, size, SHA-256) before anything reaches Android's installer.
// The network and the Android side are fakes.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:budget_app/services/app_installer.dart';
import 'package:budget_app/services/update_checker.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

/// A response that is either a redirect or a body.
class FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  FakeResponse.body(List<int> body)
    : _body = body,
      statusCode = 200,
      _location = null;
  FakeResponse.redirect(String location)
    : _body = const [],
      statusCode = 302,
      _location = location;
  FakeResponse.status(this.statusCode) : _body = const [], _location = null;

  final List<int> _body;
  final String? _location;
  @override
  final int statusCode;

  @override
  bool get isRedirect => _location != null;

  @override
  HttpHeaders get headers => _Headers(_location);

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.fromIterable([
    for (var i = 0; i < _body.length; i += 1000)
      _body.sublist(i, i + 1000 > _body.length ? _body.length : i + 1000),
  ]).listen(onData, onError: onError, onDone: onDone);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Headers implements HttpHeaders {
  _Headers(this.location);
  final String? location;
  @override
  String? value(String name) =>
      name == HttpHeaders.locationHeader ? location : null;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakePlatform implements InstallerPlatform {
  @override
  Stream<InstallResult> get results => const Stream.empty();
  bool allowed = true;
  bool settingsOpened = false;
  String? installedPath;
  List<int>? installedBytes;
  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<void> openInstallSettings() async => settingsOpened = true;
  @override
  Future<void> install(String path) async {
    installedPath = path;
    installedBytes = await File(path).readAsBytes();
  }

  @override
  Stream<double> get installing => const Stream.empty();
  @override
  Future<void> askNotifications() async {}
  @override
  Future<void> notify(UpdateNote note) async {}
  @override
  Future<void> cancelNotification() async {}
}

void main() {
  late Directory cache;
  late FakePlatform platform;
  final body = utf8.encode('pretend this is an APK ' * 200);
  late String hash;
  final apkUrl = Uri.parse(
    'https://github.com/RogerCasas/budget-app/releases/download/v0.9.0/budget-0.9.0.apk',
  );
  const cdn = 'https://release-assets.githubusercontent.com/x/budget.apk?sig=1';

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('installer_test');
    platform = FakePlatform();
    hash = (await Sha256().hash(body)).bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  });
  tearDown(() => cache.delete(recursive: true));

  AppInstaller installer(Map<String, FakeResponse> server, List<Uri> seen) =>
      AppInstaller(
        open: (url) async {
          seen.add(url);
          return server[url.toString()] ?? FakeResponse.status(404);
        },
        platform: platform,
        cacheDir: () async => cache,
      );

  ApkAsset asset({String? sha, int? size}) =>
      ApkAsset(url: apkUrl, sha256: sha ?? hash, size: size ?? body.length);

  Future<InstallProblem?> problem(Future<Object?> f) async {
    try {
      await f;
      return null;
    } on InstallError catch (e) {
      return e.problem;
    }
  }

  test(
    'downloads through GitHub\'s redirect, checks it, installs it, cleans up',
    () async {
      final seen = <Uri>[];
      final progress = <double>[];
      final outcome = await installer({
        '$apkUrl': FakeResponse.redirect(cdn),
        cdn: FakeResponse.body(body),
      }, seen).update(asset(), progress: progress.add);
      expect(outcome, InstallOutcome.started);
      expect(seen.map((u) => u.host), [
        'github.com',
        'release-assets.githubusercontent.com',
      ]);
      expect(platform.installedBytes, body);
      expect(progress.last, 1.0);
      expect(File(platform.installedPath!).existsSync(), isFalse);
    },
  );

  test(
    'without permission to install: opens the setting, downloads nothing',
    () async {
      platform.allowed = false;
      final seen = <Uri>[];
      final outcome = await installer({}, seen).update(asset());
      expect(outcome, InstallOutcome.needsPermission);
      expect(platform.settingsOpened, isTrue);
      expect(seen, isEmpty);
    },
  );

  test(
    'a file that is not the one GitHub described is never installed',
    () async {
      final server = {'$apkUrl': FakeResponse.body(body)};
      expect(
        await problem(installer(server, []).update(asset(sha: '0' * 64))),
        InstallProblem.checksum,
      );
      expect(
        await problem(
          installer({
            '$apkUrl': FakeResponse.body(body),
          }, []).update(asset(size: body.length - 1)),
        ),
        InstallProblem.checksum,
        reason: 'longer than announced',
      );
      expect(
        await problem(
          installer({
            '$apkUrl': FakeResponse.body(body),
          }, []).update(asset(size: body.length + 1)),
        ),
        InstallProblem.checksum,
        reason: 'shorter than announced',
      );
      expect(platform.installedPath, isNull);
      expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );

  test('redirects anywhere but GitHub\'s download hosts are refused', () async {
    for (final target in [
      'https://evil.example/budget.apk',
      'http://release-assets.githubusercontent.com/x',
      'https://release-assets.githubusercontent.com:8443/x',
      'https://user@objects.githubusercontent.com/x',
    ]) {
      final seen = <Uri>[];
      expect(
        await problem(
          installer({
            '$apkUrl': FakeResponse.redirect(target),
            target: FakeResponse.body(body),
          }, seen).update(asset()),
        ),
        InstallProblem.download,
        reason: target,
      );
      expect(seen, hasLength(1), reason: 'never contacted $target');
    }
  });

  test('endless redirects and server errors fail cleanly', () async {
    expect(
      await problem(
        installer({
          '$apkUrl': FakeResponse.redirect('$apkUrl'),
        }, []).update(asset()),
      ),
      InstallProblem.download,
    );
    expect(
      await problem(
        installer({'$apkUrl': FakeResponse.status(500)}, []).update(asset()),
      ),
      InstallProblem.download,
    );
    expect(platform.installedPath, isNull);
  });
}
