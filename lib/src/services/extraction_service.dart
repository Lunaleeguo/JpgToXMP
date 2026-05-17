import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:xml/xml.dart';

import '../models/extraction_result.dart';
import '../utils/file_bytes.dart';
import 'xmp_builder.dart';

class ExtractionService {
  ExtractionService({XmpBuilder? xmpBuilder}) : _xmpBuilder = xmpBuilder ?? XmpBuilder();

  final XmpBuilder _xmpBuilder;

  Future<ExtractionResult> process(PlatformFile file) async {
    final extension = (file.extension ?? '').toLowerCase();

    try {
      if (extension == 'json') {
        return _processJson(file);
      }

      return _processImage(file);
    } catch (error) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        message: '处理失败：$error',
      );
    }
  }

  Future<ExtractionResult> _processJson(PlatformFile file) async {
    final bytes = await readPlatformFileBytes(file);
    final text = utf8.decode(bytes, allowMalformed: true);

    dynamic decoded;
    try {
      decoded = json.decode(text);
    } catch (_) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'json',
        message: '该 JSON 无法解析。',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'json',
        message: '该 JSON 顶层不是对象结构，无法识别。',
      );
    }

    final exif = decoded['exif'];
    if (exif is! Map<String, dynamic>) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'json',
        message: '该 JSON 不包含 exif 节点。',
      );
    }

    final crs = exif['XMP-crs'];
    if (crs is! List || crs.isEmpty) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'json',
        message: '该 JSON 不包含 XMP-crs 信息，无法生成滤镜文件。',
      );
    }

    final grouped = <String, List<Map<String, String>>>{};
    for (final entry in exif.entries) {
      if (!entry.key.toString().startsWith('XMP-')) {
        continue;
      }

      final value = entry.value;
      if (value is! List) {
        continue;
      }

      grouped[entry.key.toString()] = value
          .whereType<Map>()
          .map(
            (item) => <String, String>{
              'tagname': '${item['tagname'] ?? ''}',
              'content': '${item['content'] ?? ''}',
            },
          )
          .where((item) => item['tagname']!.isNotEmpty)
          .toList();
    }

    if (!(grouped['XMP-crs']?.isNotEmpty ?? false)) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'json',
        message: '该 JSON 虽然包含 XMP 节点，但没有可用的 XMP-crs 参数。',
      );
    }

    final xmp = _xmpBuilder.buildFromGroupedTags(grouped);
    final outputName = _replaceExtension(file.name, '.xmp');
    final details = _collectCoreCrsDetails(grouped['XMP-crs']!);

    return ExtractionResult(
      status: ExtractionStatus.success,
      fileName: file.name,
      sourceType: 'json',
      message: '已根据 JSON 中的 XMP-crs 重建 XMP 滤镜文件。',
      generatedXmp: xmp,
      outputFileName: outputName,
      details: details,
    );
  }

  Future<ExtractionResult> _processImage(PlatformFile file) async {
    final bytes = await readPlatformFileBytes(file);
    final rawXmp = _extractRawXmp(bytes);

    if (rawXmp == null) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'image',
        message: '图片中没有检测到内嵌 XMP 数据。',
      );
    }

    if (!_containsCameraRawSettings(rawXmp)) {
      return ExtractionResult(
        status: ExtractionStatus.failure,
        fileName: file.name,
        sourceType: 'image',
        message: '图片中存在 XMP，但没有 XMP-crs 信息。',
      );
    }

    final outputName = _replaceExtension(file.name, '.xmp');

    return ExtractionResult(
      status: ExtractionStatus.success,
      fileName: file.name,
      sourceType: 'image',
      message: '已从图片内嵌元数据中提取 XMP 滤镜文件。',
      generatedXmp: rawXmp,
      outputFileName: outputName,
      details: _extractCoreDetailsFromRawXmp(rawXmp),
    );
  }

  String? _extractRawXmp(Uint8List bytes) {
    final content = latin1.decode(bytes, allowInvalid: true);

    final xpacketStart = content.indexOf('<?xpacket');
    final xpacketEnd = content.lastIndexOf('<?xpacket end=');
    if (xpacketStart != -1 && xpacketEnd != -1) {
      final packetClose = content.indexOf('?>', xpacketEnd);
      if (packetClose != -1) {
        return content.substring(xpacketStart, packetClose + 2).trim();
      }
    }

    final metaStart = content.indexOf('<x:xmpmeta');
    final metaEnd = content.indexOf('</x:xmpmeta>');
    if (metaStart != -1 && metaEnd != -1) {
      final fragment = content.substring(metaStart, metaEnd + '</x:xmpmeta>'.length).trim();
      return '''
<?xpacket begin="﻿" id="W5M0MpCehiHzreSzNTczkc9d"?>
$fragment
<?xpacket end="w"?>''';
    }

    return null;
  }

  bool _containsCameraRawSettings(String rawXmp) {
    try {
      final document = XmlDocument.parse(_stripXpacket(rawXmp));
      final descriptions =
          document.descendants.whereType<XmlElement>().where((element) => element.name.local == 'Description');
      for (final description in descriptions) {
        for (final attribute in description.attributes) {
          final prefix = attribute.name.prefix;
          if (prefix == 'crs') {
            return true;
          }
        }
        for (final child in description.childElements) {
          if (child.name.prefix == 'crs') {
            return true;
          }
        }
      }
      return rawXmp.contains('http://ns.adobe.com/camera-raw-settings/1.0/');
    } catch (_) {
      return rawXmp.contains('crs:') ||
          rawXmp.contains('http://ns.adobe.com/camera-raw-settings/1.0/');
    }
  }

  Map<String, String> _extractCoreDetailsFromRawXmp(String rawXmp) {
    const tags = <String>{
      'ColorTemperature',
      'Tint',
      'Exposure2012',
      'Contrast2012',
      'Highlights2012',
      'Shadows2012',
      'Whites2012',
      'Blacks2012',
    };

    try {
      final document = XmlDocument.parse(_stripXpacket(rawXmp));
      final details = <String, String>{};
      final descriptions =
          document.descendants.whereType<XmlElement>().where((element) => element.name.local == 'Description');
      for (final description in descriptions) {
        for (final attribute in description.attributes) {
          if (attribute.name.prefix == 'crs' && tags.contains(attribute.name.local)) {
            details[attribute.name.local] = attribute.value;
          }
        }
      }
      return details;
    } catch (_) {
      return const {};
    }
  }

  Map<String, String> _collectCoreCrsDetails(List<Map<String, String>> crsEntries) {
    const tags = <String>{
      'ColorTemperature',
      'Tint',
      'Exposure2012',
      'Contrast2012',
      'Highlights2012',
      'Shadows2012',
      'Whites2012',
      'Blacks2012',
    };

    final details = <String, String>{};
    for (final entry in crsEntries) {
      final tag = entry['tagname'];
      final value = entry['content'];
      if (tag != null && value != null && tags.contains(tag) && !details.containsKey(tag)) {
        details[tag] = value;
      }
    }
    return details;
  }

  String _replaceExtension(String fileName, String newExtension) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1) {
      return '$fileName$newExtension';
    }
    return '${fileName.substring(0, dotIndex)}$newExtension';
  }

  String _stripXpacket(String rawXmp) {
    return rawXmp
        .replaceAll(RegExp(r'<\?xpacket[^>]*\?>'), '')
        .trim();
  }
}
