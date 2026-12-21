// Takes or picks a receipt photo and reads it on the phone.
//
// SECURITY (see docs/SECURITY.md, threat T11):
// - The photo comes from the phone's own camera app or Android's photo
//   picker. Our app has no camera or storage permission: Android hands us
//   only the one picture the user chose.
// - Text recognition runs on the phone with ML Kit's bundled model. Nothing
//   is uploaded (the app only goes online for home Wi-Fi sync, and ML
//   Kit's statistics upload is removed from the manifest).
// - The photo is deleted as soon as it has been read. We keep only the
//   numbers the user confirms.

import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../util/receipt_parser.dart';

enum ReceiptSource { camera, gallery }

class ReceiptScanner {
  ReceiptScanner({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  /// ML Kit runs only on Android and iOS (not on Windows).
  static bool get isAvailable => Platform.isAndroid || Platform.isIOS;

  // GOAL: photo -> suggested total, date and shop name.
  // HOW:  1. ask Android for one photo (camera app or photo picker);
  //       2. run ML Kit text recognition on it;
  //       3. rebuild the receipt's rows from the line positions and parse.
  //       The photo file is deleted in `finally`, even if reading fails.
  // RESULT: a ReceiptGuess, or null if the user cancelled.
  Future<ReceiptGuess?> scan(ReceiptSource source) async {
    final photo = await _picker.pickImage(
      source: source == ReceiptSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // No maxWidth/maxHeight: resizing would write a second copy of the
      // photo to disk, and we want exactly one file that we then delete.
      // Do not ask for location and other photo metadata.
      requestFullMetadata: false,
    );
    if (photo == null) return null;
    try {
      return await readPhoto(photo.path);
    } finally {
      await _deleteQuietly(photo.path);
    }
  }

  /// Reads a photo file with ML Kit (no picking, no deleting). Separate
  /// so the on-device check (device_checks/) runs exactly this code.
  Future<ReceiptGuess> readPhoto(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      final lines = [
        for (final block in result.blocks)
          for (final line in block.lines)
            OcrLine(
              line.text,
              top: line.boundingBox.top,
              bottom: line.boundingBox.bottom,
              left: line.boundingBox.left,
            ),
      ];
      return parseReceipt(groupIntoRows(lines));
    } finally {
      await recognizer.close();
    }
  }

  /// Removes the temporary photo. A photo from the gallery is a copy in our
  /// own cache folder, so deleting it never touches the user's original.
  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone; nothing to do.
    }
  }
}
