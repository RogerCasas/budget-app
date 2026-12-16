// Glue between the database, the encryption and Android's file dialogs.
//
// Files are saved and opened through Android's system file dialog (the
// Storage Access Framework): you choose where the backup goes (phone
// storage, Google Drive, a USB stick...). The app needs no storage
// permission, because Android hands it only the file you picked.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';

import '../data/backup_data.dart';
import '../data/database.dart';
import 'backup_crypto.dart';

/// Backups bigger than this are refused on restore (protects memory).
const maxBackupBytes = 50 * 1024 * 1024;

class BackupService {
  BackupService(this.db);
  final AppDatabase db;

  /// Encrypts everything and asks the user where to save it.
  /// Returns false if the user cancelled the save dialog.
  Future<bool> export(String password) async {
    final json = await db.exportJson();
    final file = await encryptBackup(json, password);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final saved = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        data: file,
        fileName: 'budget-backup-$today.budgetbk',
        mimeTypesFilter: const ['application/octet-stream'],
      ),
    );
    return saved != null;
  }

  /// Asks the user for a backup file and returns its bytes (null if
  /// cancelled). The temporary copy Android gives us is deleted at once.
  Future<Uint8List?> pickFile() async {
    final path = await FlutterFileDialog.pickFile(
      params: const OpenFileDialogParams(copyFileToCacheDir: true),
    );
    if (path == null) return null;
    final f = File(path);
    try {
      if (await f.length() > maxBackupBytes) {
        throw const BackupDecryptError('This file is too big to be a backup.');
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
