// Reads the pairing QR code from a photo, on the phone (step 6d).
//
// SECURITY (see docs/SECURITY.md, threats T10 and T11):
// - Same path as receipts: the phone's own camera app takes the photo, so
//   the app needs no camera permission.
// - ML Kit's bundled barcode model reads it on the phone; nothing is
//   uploaded.
// - The photo is deleted as soon as it has been read.
// - What the QR code says is untrusted (anyone can print a QR code):
//   PairingInvite.tryParse accepts only our exact format, and pairing then
//   only trusts the computer whose certificate matches the code.

import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';

import '../sync/sync_client.dart';

/// What happened when reading the photo.
enum QrResult { cancelled, notFound }

class QrPhotoReader {
  QrPhotoReader({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  /// ML Kit runs only on Android and iOS.
  static bool get isAvailable => Platform.isAndroid || Platform.isIOS;

  // GOAL: photo of the computer's screen -> pairing invite.
  // HOW:  1. the camera app takes one photo;
  //       2. ML Kit looks for QR codes in it;
  //       3. the first one in our format wins. The photo is deleted in
  //          `finally`, even if reading fails.
  // RESULT: an invite, or a QrResult saying why there is none.
  Future<Object> read() => readAs(PairingInvite.tryParse);

  /// The same, for any QR format: [parse] returns null for codes that are
  /// not ours (used for partner pairing, step 7).
  Future<Object> readAs<T extends Object>(T? Function(String) parse) async {
    final photo = await _picker.pickImage(
      source: ImageSource.camera,
      requestFullMetadata: false,
    );
    if (photo == null) return QrResult.cancelled;
    final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
    try {
      final codes = await scanner.processImage(
        InputImage.fromFilePath(photo.path),
      );
      for (final code in codes) {
        final invite = parse(code.rawValue ?? '');
        if (invite != null) return invite;
      }
      return QrResult.notFound;
    } finally {
      await scanner.close();
      try {
        await File(photo.path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }
}
