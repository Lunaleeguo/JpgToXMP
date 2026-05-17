import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPlatformFileBytes(PlatformFile file) async {
  if (file.bytes != null) {
    return file.bytes!;
  }

  final path = file.path;
  if (path == null) {
    throw Exception('无法读取文件内容：文件路径为空。');
  }

  return File(path).readAsBytes();
}
