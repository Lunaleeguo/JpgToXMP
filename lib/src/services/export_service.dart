import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class ExportService {
  Future<List<File>> writeManyXmpToDirectory({
    required Directory directory,
    required List<MapEntry<String, String>> files,
  }) async {
    if (files.isEmpty) {
      throw const FileSystemException('没有可导出的 XMP 文件。');
    }

    await directory.create(recursive: true);

    final written = <File>[];
    for (final entry in files) {
      final sanitizedName = entry.key.trim();
      if (sanitizedName.isEmpty) {
        continue;
      }

      final file = File('${directory.path}/$sanitizedName');
      await file.writeAsString(entry.value);
      written.add(file);
    }

    if (written.isEmpty) {
      throw const FileSystemException('导出失败，未能写入任何 XMP 文件。');
    }

    return written;
  }

  Future<Uint8List> readBytes(File file) {
    return file.readAsBytes();
  }

  Future<List<String>> saveManyXmpWithSystemDialog({
    required List<MapEntry<String, String>> files,
  }) async {
    if (files.isEmpty) {
      throw const FileSystemException('没有可导出的 XMP 文件。');
    }

    final savedPaths = <String>[];
    for (final entry in files) {
      final sanitizedName = entry.key.trim();
      if (sanitizedName.isEmpty) {
        continue;
      }

      final path = await FilePicker.platform.saveFile(
        fileName: sanitizedName,
        type: FileType.custom,
        allowedExtensions: const <String>['xmp'],
        bytes: Uint8List.fromList(utf8.encode(entry.value)),
      );

      if (path == null || path.isEmpty) {
        continue;
      }

      savedPaths.add(path);
    }

    if (savedPaths.isEmpty) {
      throw const FileSystemException('未保存任何 XMP 文件。');
    }

    return savedPaths;
  }

  Future<void> openDirectory(String path) async {
    if (Platform.isMacOS) {
      await Process.run('open', <String>[path]);
      return;
    }

    throw UnsupportedError('当前平台暂未实现打开导出目录。');
  }
}
