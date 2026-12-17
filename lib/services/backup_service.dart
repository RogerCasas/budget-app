// Glue between the database, the encryption and the system file dialogs.
//
// On Android, files are saved and opened through the system file dialog
// (the Storage Access Framework): you choose where the backup goes (phone
// storage, Google Drive, a USB stick...). The app needs no storage
// permission, because Android hands it only the file you picked.
// On Windows, the usual Save / Open dialogs (file_selector) do the same.

import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';

import '../data/backup_data.dart';
import '../data/database.dart';
import 'backup_crypto.dart';

/// Backups bigger than this are refused on restore (protects memory).
const maxBackupBytes = 50 * 1024 * 1024;

/// Windows, macOS or Linux: flutter_file_dialog only works on phones.
bool get _isDesktop =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

class BackupService {
  BackupService(this.db);
  final AppDatabase db;

  /// Encrypts everything and asks the user where to save it.
  /// Returns false if the user cancelled the save dialog.
  Future<bool> export(String password) async {
    final json = await db.exportJson();
    final file = await encryptBackup(json, password);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final name = 'budget-backup-$today.budgetbk';
    if (_isDesktop) {
      final where = await getSaveLocation(suggestedName: name);
      if (where == null) return false;
      await XFile.fromData(file, name: name).saveTo(where.path);
      return true;
    }
    final saved = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        data: file,
        fileName: name,
        mimeTypesFilter: const ['application/octet-stream'],
      ),
    );
    return saved != null;
  }

  /// Asks the user for a backup file and returns its bytes (null if
  /// cancelled). The temporary copy Android gives us is deleted at once.
  Future<Uint8List?> pickFile() async {
    if (_isDesktop) {
      // A desktop dialog returns the real file: read it, never delete it.
      final picked = await openFile();
      if (picked == null) return null;
      if (await picked.length() > maxBackupBytes) {
        throw const BackupDecryptError(BackupProblem.tooBig);
      }
      return picked.readAsBytes();
    }
    final path = await FlutterFileDialog.pickFile(
      params: const OpenFileDialogParams(copyFileToCacheDir: true),
    );
    if (path == null) return null;
    final f = File(path);
    try {
      if (await f.length() > maxBackupBytes) {
        throw const BackupDecryptError(BackupProblem.tooBig);
      }
      return await f.readAsBytes();
    } finally {
      try {
        await f.delete();
      } on FileSystemException {
        // already gone
      }
    }
  }

  /// Decrypts and restores. Throws [BackupDecryptError] or
  /// [BackupFormatError] with a message that can be shown to the user.
  Future<BackupSummary> restore(Uint8List file, String password) async {
    final json = await decryptBackup(file, password);
    return db.importJson(json);
  }
}
