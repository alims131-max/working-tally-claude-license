import 'dart:typed_data';

import 'attachment_files_web.dart'
    if (dart.library.io) 'attachment_files_io.dart'
    as platform;

/// Holds the photos and PDFs people send, so a saved chat can still use them.
abstract interface class AttachmentFiles {
  /// Files in the app's private folder. Browsers have no such folder, so there
  /// they last until the page is closed.
  factory AttachmentFiles.onDevice() => platform.openAttachmentFiles();

  Future<void> write(String id, Uint8List bytes);

  /// Null when the file is no longer there.
  Future<Uint8List?> read(String id);

  Future<void> delete(String id);
}

class AttachmentsInMemory implements AttachmentFiles {
  final _files = <String, Uint8List>{};

  @override
  Future<void> write(String id, Uint8List bytes) async => _files[id] = bytes;

  @override
  Future<Uint8List?> read(String id) async => _files[id];

  @override
  Future<void> delete(String id) async => _files.remove(id);
}
