// Moves update files for shared expenses (step 7) in and out of the app.
//
// On the phone, "Send update" opens Android's share sheet (share_plus), so
// you pick WhatsApp, Telegram, email... The file goes through a private
// file provider that only lends it to the app you pick; no permission is
// needed. "Import update" uses the system file dialog, as for backups.
// On a computer, the usual Save / Open dialogs (file_selector).

import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:share_plus/share_plus.dart';

import '../sync/partner.dart';

bool get _isDesktop =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

class SharedFiles {
  /// Name of today's update file, e.g. budget-shared-2027-01-09.bshare.
  static String fileName(DateTime now) =>
      'budget-shared-${now.toIso8601String().substring(0, 10)}.bshare';

  /// Hands the file to the share sheet (phone) or a Save dialog
  /// (computer). Returns false if cancelled.
  Future<bool> send(Uint8List bytes, String name) async {
    if (_isDesktop) {
      final where = await getSaveLocation(suggestedName: name);
      if (where == null) return false;
      await XFile.fromData(bytes, name: name).saveTo(where.path);
      return true;
    }
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: name,
            mimeType: 'application/octet-stream',
          ),
        ],
        fileNameOverrides: [name],
      ),
    );
    return result.status != ShareResultStatus.dismissed;
  }

  /// Asks for an update file and returns its bytes (null if cancelled).
  /// The temporary copy Android gives us is deleted at once.
  Future<Uint8List?> pick() async {
    if (_isDesktop) {
      final picked = await openFile();
      if (picked == null) return null;
      if (await picked.length() > maxUpdateBytes) {
        throw const UpdateFileError(UpdateProblem.tooBig);
      }
      return picked.readAsBytes();
    }
    final path = await FlutterFileDialog.pickFile(
      params: const OpenFileDialogParams(copyFileToCacheDir: true),
    );
    if (path == null) return null;
    final f = File(path);
    try {
      if (await f.length() > maxUpdateBytes) {
        throw const UpdateFileError(UpdateProblem.tooBig);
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
}
