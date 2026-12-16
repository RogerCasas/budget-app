// Settings: app lock, and encrypted backup / restore.

import 'package:material_ui/material_ui.dart';

import '../data/backup_data.dart';
import '../data/database.dart';
import '../services/backup_crypto.dart';
import '../services/backup_service.dart';
import 'lock_gate.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.db,
    required this.lock,
    this.backup,
  });
  final AppDatabase db;
  final LockController lock;

  /// Tests pass a fake; null means the real one.
  final BackupService? backup;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  late final BackupService _backup = widget.backup ?? BackupService(widget.db);

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggleLock(bool on) async {
    final ok = await widget.lock.setEnabled(on);
    if (!mounted) return;
    if (!ok) {
      _say(
        'Could not turn on the lock. Set up a fingerprint or screen lock '
        'in your phone settings first.',
      );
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
      if (saved) _say('Backup saved.');
    } catch (_) {
      _say('Could not create the backup.');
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
        title: const Text('Replace all data?'),
        content: const Text(
          'Everything currently in the app will be replaced by the backup. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirmRestore'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final s = await _backup.restore(file, password);
      _say(
        'Restored ${s.transactions} entries and ${s.categories} categories.',
      );
    } on BackupDecryptError catch (e) {
      _say(e.message);
    } on BackupFormatError catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not restore this backup.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          children: [
            if (_busy) const LinearProgressIndicator(),
            const _Header('Security'),
            SwitchListTile(
              key: const Key('lockSwitch'),
              secondary: const Icon(Icons.fingerprint),
              title: const Text('App lock'),
              subtitle: const Text(
                'Ask for fingerprint or phone PIN when opening the app and '
                'after 1 minute in the background',
              ),
              value: widget.lock.enabled,
              onChanged: _toggleLock,
            ),
            const _Header('Backup'),
            ListTile(
              key: const Key('exportTile'),
              leading: const Icon(Icons.upload_file),
              title: const Text('Create encrypted backup'),
              subtitle: const Text(
                'Protected by a password. Save it anywhere, e.g. Google Drive '
                'or your computer.',
              ),
              onTap: _export,
            ),
            ListTile(
              key: const Key('restoreTile'),
              leading: const Icon(Icons.restore),
              title: const Text('Restore from backup'),
              subtitle: const Text('Replaces all data in the app'),
              onTap: _restore,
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
    return AlertDialog(
      title: Text(widget.confirm ? 'Backup password' : 'Enter backup password'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.confirm)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Use at least $minBackupPasswordLength characters and keep '
                  'it in your password manager. Without it the backup can '
                  'never be opened, not even by us.',
                ),
              ),
            TextFormField(
              key: const Key('passwordField'),
              controller: _pw,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (v) =>
                  widget.confirm && (v ?? '').length < minBackupPasswordLength
                  ? 'At least $minBackupPasswordLength characters'
                  : (v ?? '').isEmpty
                  ? 'Enter the password'
                  : null,
            ),
            if (widget.confirm)
              TextFormField(
                key: const Key('passwordField2'),
                controller: _pw2,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'Repeat password'),
                validator: (v) =>
                    v != _pw.text ? 'The passwords do not match' : null,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('passwordOk'),
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _pw.text);
            }
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}
