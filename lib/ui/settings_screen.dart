// Settings: app lock, and encrypted backup / restore.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../util/app_clock.dart';
import '../data/backup_data.dart';
import '../data/database.dart';
import '../l10n/app_localizations.dart';
import '../services/app_installer.dart';
import '../services/appearance.dart';
import '../services/language.dart';
import '../services/backup_crypto.dart';
import '../services/backup_service.dart';
import '../services/update_checker.dart';
import '../sync/auto_sync.dart';
import '../sync/sync_setup.dart';
import 'categories_screen.dart';
import 'lock_gate.dart';
import 'sync_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.db,
    required this.lock,
    required this.language,
    this.backup,
    this.sync,
    this.updates,
  });
  final AppDatabase db;
  final LockController lock;
  final LanguageController language;

  /// Tests pass a fake; null means the real one.
  final BackupService? backup;

  /// Tests pass memory stores; null means the real ones.
  final SyncSetup? sync;

  /// Tests pass a fake; null means the real one (GitHub).
  final UpdateChecker? updates;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  late final BackupService _backup = widget.backup ?? BackupService(widget.db);
  late final UpdateChecker _updates = widget.updates ?? UpdateChecker();
  bool _autoUpdates = false;

  @override
  void initState() {
    super.initState();
    _updates.settings.autoCheck().then((on) {
      if (mounted) setState(() => _autoUpdates = on);
    });
  }

  Future<void> _setAutoUpdates(bool on) async {
    setState(() => _autoUpdates = on);
    try {
      await _updates.settings.setAutoCheck(on);
    } catch (_) {
      if (mounted) setState(() => _autoUpdates = !on);
    }
  }

  // GOAL: the "Search for updates" button.
  // HOW:  one request to GitHub, then a dialog with what it found; if a
  //       newer version exists, "Download" opens its page in the browser.
  // RESULT: updating is two taps, and the app itself never installs code.
  Future<void> _searchUpdates() async {
    setState(() => _busy = true);
    final result = await _updates.check();
    if (!mounted) return;
    setState(() => _busy = false);
    await showUpdateResult(context, result);
  }

  // GOAL: one tap to sync with every paired computer, without opening
  //       the Sync screen.
  // HOW:  the same code automatic sync uses, but it runs even when
  //       automatic sync is off, and says how it went.
  // RESULT: a short message: received changes, or who couldn't be reached.
  Future<void> _syncAll(AutoSync auto) async {
    final l = AppLocalizations.of(context);
    final r = await auto.syncAll();
    if (!mounted || r == null) return;
    if (r.failed.isNotEmpty) {
      _say(l.syncUnreachable(r.failed.join(', ')));
    } else if (r.synced == 0) {
      _say(l.syncAllNone);
    } else {
      _say(l.syncAllDone(r.received));
    }
  }

  // GOAL: pick light, dark or the device's mode, and an accent colour.
  // HOW:  the AppearanceController (above MaterialApp) rebuilds the app
  //       with the new theme at once and saves the choice on this device.
  // RESULT: an "Appearance" section; hidden when a test shows this screen
  //       without the app around it.
  List<Widget> _appearancePart(AppLocalizations l) {
    final look = AppearanceController.maybeOf(context);
    if (look == null) return const [];
    String accentName(String key) => switch (key) {
      'teal' => l.accentTeal,
      'blue' => l.accentBlue,
      'indigo' => l.accentIndigo,
      'purple' => l.accentPurple,
      'orange' => l.accentOrange,
      _ => l.accentGreen,
    };
    return [
      _Header(l.appearance),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: SegmentedButton<ThemeMode>(
          key: const Key('themeMode'),
          segments: [
            ButtonSegment(
              value: ThemeMode.system,
              icon: const Icon(Icons.brightness_auto),
              label: Text(l.themeSystem),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              icon: const Icon(Icons.light_mode),
              label: Text(l.themeLight),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              icon: const Icon(Icons.dark_mode),
              label: Text(l.themeDark),
            ),
          ],
          selected: {look.mode},
          onSelectionChanged: (s) => look.set(mode: s.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final e in accentColors.entries)
              Tooltip(
                message: accentName(e.key),
                child: InkWell(
                  key: Key('accent_${e.key}'),
                  customBorder: const CircleBorder(),
                  onTap: () => look.set(accent: e.key),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: e.value,
                    child: look.accent == e.key
                        ? Icon(
                            Icons.check,
                            color: Colors.white,
                            semanticLabel: accentName(e.key),
                          )
                        : Semantics(label: accentName(e.key)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggleLock(bool on) async {
    final ok = await widget.lock.setEnabled(on);
    if (!mounted) return;
    if (!ok) {
      _say(AppLocalizations.of(context).lockEnableFailed);
    }
    setState(() {});
  }

  Future<void> _export() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(confirm: true),
    );
    if (password == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final saved = await _backup.export(password);
      if (saved && mounted) _say(AppLocalizations.of(context).backupSaved);
    } catch (_) {
      if (mounted) _say(AppLocalizations.of(context).backupFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final file = await _backup.pickFile();
    if (file == null || !mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(confirm: false),
    );
    if (password == null || !mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(ctx).replaceAllQuestion),
        content: Text(AppLocalizations.of(ctx).replaceAllBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocalizations.of(ctx).cancel),
          ),
          FilledButton(
            key: const Key('confirmRestore'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocalizations.of(ctx).replace),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final s = await _backup.restore(file, password);
      if (mounted) {
        _say(
          AppLocalizations.of(context).restored(s.transactions, s.categories),
        );
      }
    } on BackupDecryptError catch (e) {
      if (mounted) _say(_problemText(e.reason));
    } on BackupFormatError catch (e) {
      if (mounted) _say(_problemText(e.reason));
    } catch (_) {
      if (mounted) _say(AppLocalizations.of(context).restoreFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _problemText(BackupProblem p) {
    final l = AppLocalizations.of(context);
    return switch (p) {
      BackupProblem.notBackup => l.errNotBackup,
      BackupProblem.newerVersion => l.errNewerVersion,
      BackupProblem.differentVersion => l.errDifferentVersion,
      BackupProblem.damaged => l.errDamaged,
      BackupProblem.wrongPassword => l.errWrongPassword,
      BackupProblem.tooBig => l.errTooBig,
      BackupProblem.invalidContents => l.errInvalidContents,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          children: [
            // Always 4 pixels high, so starting a check doesn't push the
            // whole list down and back up (Roger, 26 Dec 2026).
            SizedBox(
              height: 4,
              child: _busy ? const LinearProgressIndicator() : null,
            ),
            _Header(l.language),
            // GOAL: change language instantly.
            // HOW:  the LanguageController notifies the app, which rebuilds
            //       with the new locale; the choice is saved for next time.
            // RESULT: no restart needed.
            RadioGroup<String>(
              groupValue: widget.language.code,
              onChanged: (code) async {
                await widget.language.set(code!);
                if (mounted) setState(() {});
              },
              child: Column(
                children: [
                  for (final entry in {
                    'system': l.languageSystem,
                    ...supportedLanguages,
                  }.entries)
                    RadioListTile<String>(
                      key: Key('language_${entry.key}'),
                      value: entry.key,
                      title: Text(entry.value),
                    ),
                ],
              ),
            ),
            ..._appearancePart(l),
            _Header(l.security),
            SwitchListTile(
              key: const Key('lockSwitch'),
              secondary: const Icon(Icons.fingerprint),
              title: Text(l.appLock),
              subtitle: Text(l.appLockSubtitle),
              value: widget.lock.enabled,
              onChanged: _toggleLock,
            ),
            ListTile(
              key: const Key('categoriesTile'),
              leading: const Icon(Icons.category_outlined),
              title: Text(l.categoriesTile),
              subtitle: Text(l.categoriesTileSubtitle),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CategoriesScreen(db: widget.db),
                ),
              ),
            ),
            _Header(l.syncTitle),
            ListTile(
              key: const Key('syncTile'),
              leading: const Icon(Icons.sync),
              title: Text(l.syncTile),
              subtitle: Text(l.syncTileSubtitle),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SyncScreen(
                    db: widget.db,
                    setup: widget.sync ?? SyncSetup(),
                  ),
                ),
              ),
            ),
            if (AutoSync.current case final auto? when !auto.setup.canHost)
              ListTile(
                key: const Key('syncAllTile'),
                leading: const Icon(Icons.sync_alt),
                title: Text(l.syncNow),
                subtitle: Text(l.syncAllSubtitle),
                onTap: () => _syncAll(auto),
              ),
            _Header(l.updatesSection),
            ListTile(
              key: const Key('searchUpdatesTile'),
              leading: const Icon(Icons.system_update),
              title: Text(l.searchUpdates),
              subtitle: Text(
                l.thisVersion(appVersion.isEmpty ? l.devBuild : appVersion),
              ),
              onTap: _searchUpdates,
            ),
            SwitchListTile(
              key: const Key('autoUpdatesSwitch'),
              secondary: const Icon(Icons.update),
              title: Text(l.autoUpdates),
              subtitle: Text(l.autoUpdatesSubtitle),
              value: _autoUpdates,
              onChanged: _setAutoUpdates,
            ),
            _Header(l.backupSection),
            ListTile(
              key: const Key('exportTile'),
              leading: const Icon(Icons.upload_file),
              title: Text(l.createBackup),
              subtitle: Text(l.createBackupSubtitle),
              onTap: _export,
            ),
            ListTile(
              key: const Key('restoreTile'),
              leading: const Icon(Icons.restore),
              title: Text(l.restoreBackup),
              subtitle: Text(l.restoreBackupSubtitle),
              onTap: _restore,
            ),
            _Header(l.about),
            // GOAL: credit every library the app ships with.
            // HOW:  Flutter collects each package's LICENSE file at build
            //       time; showLicensePage lists them, with ours on top.
            // RESULT: the app meets the licenses' "keep the notice" rule.
            ListTile(
              key: const Key('licensesTile'),
              leading: const Icon(Icons.info_outline),
              title: Text(l.licenses),
              subtitle: Text(l.licensesSubtitle),
              onTap: () => showLicensePage(
                context: context,
                applicationName: l.appTitle,
                applicationIcon: Image.asset(
                  'assets/logo/app_icon.png',
                  width: 64,
                  height: 64,
                ),
                applicationLegalese: '© 2026 Roger Casas · Apache License 2.0',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// Asks for the backup password (twice when creating a backup).
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});
  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.confirm ? l.backupPassword : l.enterBackupPassword),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.confirm)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(l.backupPasswordHint(minBackupPasswordLength)),
              ),
            TextFormField(
              key: const Key('passwordField'),
              controller: _pw,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: l.password),
              validator: (v) =>
                  widget.confirm && (v ?? '').length < minBackupPasswordLength
                  ? l.passwordMin(minBackupPasswordLength)
                  : (v ?? '').isEmpty
                  ? l.enterPassword
                  : null,
            ),
            if (widget.confirm)
              TextFormField(
                key: const Key('passwordField2'),
                controller: _pw2,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: l.repeatPassword),
                validator: (v) => v != _pw.text ? l.passwordsMismatch : null,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('passwordOk'),
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _pw.text);
            }
          },
          child: Text(l.ok),
        ),
      ],
    );
  }
}

/// Shows what an update check found; offers the download if there is one.
Future<void> showUpdateResult(
  BuildContext context,
  UpdateResult result, {
  AppInstaller? installer,
}) {
  final l = AppLocalizations.of(context);
  final (String title, String? body) = switch (result) {
    UpdateAvailable(:final version, :final apk) => (
      l.updateAvailable(version),
      apk != null ? l.updateInstallBody : l.updateAvailableBody,
    ),
    UpToDate(:final version) => (l.upToDate(version), null),
    NoRelease() => (l.noRelease, null),
    CheckFailed() => (l.checkFailed, null),
  };
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        if (result is UpdateAvailable) ...[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          if (result.apk != null)
            FilledButton(
              key: const Key('installUpdate'),
              onPressed: () {
                Navigator.pop(ctx);
                installUpdate(context, result, installer: installer);
              },
              child: Text(l.updateInstall),
            )
          else
            FilledButton(
              key: const Key('downloadUpdate'),
              onPressed: () {
                Navigator.pop(ctx);
                openReleasePage(result.pageUrl);
              },
              child: Text(l.updateDownload),
            ),
        ] else
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok)),
      ],
    ),
  );
}

// GOAL: one-tap update on Android (T16 in docs/SECURITY.md).
// HOW:  a dialog with a progress bar while the APK downloads and is
//       checked; then Android's own install screen takes over. If Budget
//       may not install apps yet, Android's settings page opens and a
//       note says what to switch on. Any failure offers the browser
//       download instead.
// RESULT: Android asks "Do you want to update this app?".
Future<void> installUpdate(
  BuildContext context,
  UpdateAvailable update, {
  AppInstaller? installer,
}) async {
  final apk = update.apk;
  if (apk == null) return;
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final progress = ValueNotifier<double>(0);
  // What the dialog says: downloading (with a bar), then handing the file
  // to Android (a few seconds, a spinning bar), then what happens next.
  final handedOver = ValueNotifier<bool>(false);
  // Android's own install progress after you tap its confirm button; null
  // until then.
  final installing = ValueNotifier<double?>(null);
  // Android's answer when the update didn't happen (cancelled, blocked,
  // failed); null while waiting.
  final result = ValueNotifier<InstallResult?>(null);
  final inst = installer ?? AppInstaller();
  // GOAL: follow the update in the phone's notifications too (Roger, 26
  //       Dec 2026, like Grayjay), so you can leave Budget meanwhile.
  // HOW:  ask for the permission now, the moment it's needed (Android 13+
  //       only, not awaited: the update goes on either way). Then mirror
  //       each step of the dialog into one quiet notification. Download
  //       steps are sent at most every 300 ms (Android drops faster ones).
  //       On success Android stops Budget and the new version removes the
  //       notification, so its going away means "done".
  // RESULT: a moving notification from Update until the new version.
  unawaited(inst.askNotifications());
  void note({String? text, double? progress, bool error = false}) => unawaited(
    inst.notify(
      UpdateNote(
        channel: l.updateNotifChannel,
        title: error ? l.updateNotifFailed : l.updateNotifTitle(update.version),
        text: text,
        progress: progress,
        error: error,
      ),
    ),
  );
  var lastNote = DateTime.fromMillisecondsSinceEpoch(0);
  void onDownload(double v) {
    progress.value = v;
    final now = appNow();
    if (v < 1 && now.difference(lastNote).inMilliseconds < 300) return;
    lastNote = now;
    note(
      text: v < 1 ? l.updateNotifDownloading : l.updateNotifConfirm,
      progress: v < 1 ? v : -1,
    );
  }

  final sub = inst.installing.listen((v) {
    if (installing.value == null) {
      note(text: l.updateNotifInstalling, progress: -1);
    }
    installing.value = v;
  });
  final resultSub = inst.results.listen((r) {
    result.value = r;
    if (r == InstallResult.cancelled) {
      unawaited(inst.cancelNotification()); // you did it, nothing to say
    } else {
      note(text: l.updateNotifSeeWhy, error: true);
    }
  });
  note(text: l.updateNotifDownloading, progress: 0);
  var open = true;
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([handedOver, result]),
        builder: (ctx, _) => result.value != null
            ? _updateResultDialog(ctx, l, result.value!, update)
            : _updateProgressDialog(
                ctx,
                l,
                handedOver.value,
                progress,
                installing,
              ),
      ),
    ).then((_) {
      open = false;
      sub.cancel();
      resultSub.cancel();
    }),
  );
  InstallOutcome? outcome;
  try {
    outcome = await inst.update(apk, progress: onDownload);
  } on InstallError {
    outcome = null;
  }
  // GOAL: never leave you guessing while Android takes over.
  // HOW:  on success the dialog stays and says that Android will ask you
  //       to confirm and that Budget closes during the update (Android
  //       must stop an app to replace it). If you cancel Android's
  //       question, OK closes the dialog.
  // RESULT: a message on screen from the tap until Android's own screen.
  if (outcome == InstallOutcome.started) {
    handedOver.value = true;
    note(text: l.updateNotifConfirm, progress: -1);
    return;
  }
  // Not started (no permission yet, or download failed): the snackbar
  // says why, so no notification stays behind.
  unawaited(inst.cancelNotification());
  if (open) navigator.pop();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      outcome == InstallOutcome.needsPermission
          ? SnackBar(
              content: Text(l.updateAllowInstall),
              duration: const Duration(seconds: 15),
            )
          : SnackBar(
              content: Text(l.updateInstallFailed),
              duration: const Duration(seconds: 10),
              action: SnackBarAction(
                label: l.updateDownload,
                onPressed: () => openReleasePage(update.pageUrl),
              ),
            ),
    );
}

// GOAL: the update dialog while things are going well.
// HOW:  downloading (bar) → handing over (spinning bar) → "confirm on
//       Android" → "Installing…" (spinning circle). It stays open until
//       Android stops Budget or answers; "Close" only hides it.
// RESULT: no "OK" to press and then wonder (Roger, 26 Dec 2026).
Widget _updateProgressDialog(
  BuildContext ctx,
  AppLocalizations l,
  bool handedOver,
  ValueNotifier<double> progress,
  ValueNotifier<double?> installing,
) => AlertDialog(
  content: handedOver
      ? ValueListenableBuilder<double?>(
          valueListenable: installing,
          builder: (_, v, _) => v == null
              ? Text(l.updateConfirmOnAndroid, key: const Key('updateNext'))
              : Column(
                  key: const Key('updateInstalling'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.updateInstalling),
                    const SizedBox(height: 16),
                    // A spinning circle, not a bar: Android reports
                    // progress rarely, so a bar looked stuck (Roger, 0.9.5).
                    const Center(child: CircularProgressIndicator()),
                  ],
                ),
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, v, _) =>
                  Text(v < 1 ? l.updateDownloading : l.updateHandingOver),
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<double>(
              valueListenable: progress,
              // Unknown length while Android receives the file.
              builder: (_, v, _) =>
                  LinearProgressIndicator(value: v < 1 ? v : null),
            ),
          ],
        ),
  actions: handedOver
      ? [
          TextButton(
            key: const Key('updateHide'),
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.updateHide),
          ),
        ]
      : null,
);

// GOAL: say plainly why the update didn't happen, and what to do.
// HOW:  Android's final status (cancelled, blocked, no space, other)
//       picks the text; blocked and failed offer the browser download.
// RESULT: a failed update is never silent (Roger, 26 Dec 2026: Auto
//         Blocker stopped it and nothing was shown).
Widget _updateResultDialog(
  BuildContext ctx,
  AppLocalizations l,
  InstallResult r,
  UpdateAvailable update,
) => AlertDialog(
  key: Key('updateResult_${r.name}'),
  icon: Icon(
    r == InstallResult.cancelled ? Icons.info_outline : Icons.error_outline,
  ),
  content: Text(switch (r) {
    InstallResult.cancelled => l.updateCancelled,
    InstallResult.blocked => l.updateBlocked,
    InstallResult.storage => l.updateNoSpace,
    InstallResult.failed => l.updateFailedAndroid,
  }),
  actions: [
    if (r == InstallResult.blocked || r == InstallResult.failed)
      TextButton(
        onPressed: () => openReleasePage(update.pageUrl),
        child: Text(l.updateDownload),
      ),
    FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok)),
  ],
);

/// The gear button that opens Settings, shown on every tab (feedback F14).
class SettingsButton extends StatelessWidget {
  const SettingsButton({
    super.key,
    required this.db,
    required this.lock,
    required this.language,
  });
  final AppDatabase db;
  final LockController lock;
  final LanguageController language;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context).settings,
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(db: db, lock: lock, language: language),
      ),
    ),
  );
}
