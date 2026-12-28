import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'attachment_files.dart';

AttachmentFiles openAttachmentFiles() => _AttachmentsOnDisk();

class _AttachmentsOnDisk implements AttachmentFiles {
  late final Future<Directory> _folder = _openFolder();

  static Future<Directory> _openFolder() async {
    final home = await getApplicationSupportDirectory();
    return Directory('${home.path}/attachments').create(recursive: true);
  }

  Future<File> _file(String id) async => File('${(await _folder).path}/$id');

  @override
  Future<void> write(String id, Uint8List bytes) async =>
      (await _file(id)).writeAsBytes(bytes, flush: true);

  @override
  Future<Uint8List?> read(String id) async {
    final file = await _file(id);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }
}
