import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';

import '../models.dart';

/// The largest file to send. Gemini takes more, but every question sends the
/// whole file again, and that has to stay quick on a phone.
const maxFileSize = 20 * 1024 * 1024;

/// A file that can't be used, with [message] for the person who chose it.
class FileRefused implements Exception {
  const FileRefused(this.message);

  final String message;
}

abstract interface class FilePicking {
  bool get hasCamera;

  /// These return null when nothing was chosen and fail with [FileRefused] when
  /// the choice can't be used.
  Future<ChosenFile?> photo({required bool fromCamera});
  Future<ChosenFile?> pdf();
}

class DeviceFilePicking implements FilePicking {
  const DeviceFilePicking();

  static final _images = ImagePicker();

  @override
  bool get hasCamera => _images.supportsImageSource(ImageSource.camera);

  @override
  Future<ChosenFile?> photo({required bool fromCamera}) async {
    final XFile? file;
    try {
      file = await _images.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        // Sharp enough to read small print, and far smaller to send.
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 88,
        requestFullMetadata: false,
      );
    } on PlatformException catch (error) {
      debugPrint('No photo: $error');
      throw FileRefused(
        fromCamera
            ? 'I can’t use the camera. Allow it in your phone’s settings.'
            : 'I can’t open your photos. Allow them in your phone’s settings.',
      );
    }
    if (file == null) return null;
    return checkPhoto(file.name, await file.readAsBytes());
  }

  @override
  Future<ChosenFile?> pdf() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
          uniformTypeIdentifiers: ['com.adobe.pdf'],
        ),
      ],
    );
    if (file == null) return null;
    if (await file.length() > maxFileSize) throw _tooLarge;
    return checkPdf(file.name, await file.readAsBytes());
  }
}

const _tooLarge = FileRefused('That file is over 20 MB. Choose a smaller one.');

ChosenFile checkPhoto(String name, Uint8List bytes) {
  if (bytes.length > maxFileSize) throw _tooLarge;
  final type = lookupMimeType(name, headerBytes: bytes.take(32).toList());
  // The kinds of picture Gemini can look at.
  const known = {
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/heic',
    'image/heif',
  };
  if (!known.contains(type)) {
    throw const FileRefused('Choose a JPEG, PNG or WebP photo.');
  }
  // Phones give photos names that mean nothing to people.
  return ChosenFile(name: 'Photo', mimeType: type!, bytes: bytes);
}

ChosenFile checkPdf(String name, Uint8List bytes) {
  if (bytes.length > maxFileSize) throw _tooLarge;
  // A name can say anything. Real PDFs say so within their first 1024 bytes.
  if (!String.fromCharCodes(bytes.take(1024)).contains('%PDF-')) {
    throw const FileRefused('That file is not a PDF.');
  }
  return ChosenFile(name: name, mimeType: 'application/pdf', bytes: bytes);
}
