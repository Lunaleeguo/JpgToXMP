import 'package:xml/xml.dart';

class XmpBuilder {
  static const _namespaceMap = <String, String>{
    'XMP-x': 'adobe:ns:meta/',
    'XMP-xmp': 'http://ns.adobe.com/xap/1.0/',
    'XMP-aux': 'http://ns.adobe.com/exif/1.0/aux/',
    'XMP-exifEX': 'http://cipa.jp/exif/1.0/',
    'XMP-photoshop': 'http://ns.adobe.com/photoshop/1.0/',
    'XMP-xmpMM': 'http://ns.adobe.com/xap/1.0/mm/',
    'XMP-dc': 'http://purl.org/dc/elements/1.1/',
    'XMP-crs': 'http://ns.adobe.com/camera-raw-settings/1.0/',
  };

  String buildFromGroupedTags(Map<String, List<Map<String, String>>> groups) {
    final builder = XmlBuilder();

    builder.processing('xpacket', 'begin="﻿" id="W5M0MpCehiHzreSzNTczkc9d"');
    builder.element(
      'x:xmpmeta',
      namespaces: {'x': 'adobe:ns:meta/'},
      attributes: {'x:xmptk': _readToolkit(groups)},
      nest: () {
        builder.element(
          'rdf:RDF',
          namespaces: {'rdf': 'http://www.w3.org/1999/02/22-rdf-syntax-ns#'},
          nest: () {
            builder.element(
              'rdf:Description',
              namespaces: _descriptionNamespaces(groups),
              attributes: _descriptionAttributes(groups),
              nest: () {
                _buildRepeatedChildren(builder, groups);
              },
            );
          },
        );
      },
    );
    builder.processing('xpacket', 'end="w"');

    final document = builder.buildDocument();
    return document.toXmlString(pretty: true, indent: ' ');
  }

  String _readToolkit(Map<String, List<Map<String, String>>> groups) {
    final items = groups['XMP-x'] ?? const [];
    for (final item in items) {
      if (item['tagname'] == 'XMPToolkit' && (item['content']?.isNotEmpty ?? false)) {
        return item['content']!;
      }
    }
    return 'Adobe XMP Core 6.0';
  }

  Map<String, String> _descriptionNamespaces(Map<String, List<Map<String, String>>> groups) {
    final namespaces = <String, String>{};
    for (final entry in groups.entries) {
      final ns = _namespaceMap[entry.key];
      if (ns == null || entry.key == 'XMP-x') {
        continue;
      }
      final prefix = entry.key.split('-').last;
      namespaces[prefix] = ns;
    }
    return namespaces;
  }

  Map<String, String> _descriptionAttributes(Map<String, List<Map<String, String>>> groups) {
    final attrs = <String, String>{'rdf:about': ''};

    for (final entry in groups.entries) {
      final groupName = entry.key;
      if (!_namespaceMap.containsKey(groupName) || groupName == 'XMP-x') {
        continue;
      }

      final prefix = groupName.split('-').last;
      final counts = <String, int>{};
      for (final item in entry.value) {
        final tag = item['tagname'];
        if (tag == null) {
          continue;
        }
        counts[tag] = (counts[tag] ?? 0) + 1;
      }

      for (final item in entry.value) {
        final tag = item['tagname'];
        final content = item['content'];
        if (tag == null || content == null || counts[tag] != 1) {
          continue;
        }
        if (_mustUseChildElement(tag, content)) {
          continue;
        }
        attrs['$prefix:$tag'] = content;
      }
    }

    return attrs;
  }

  void _buildRepeatedChildren(
    XmlBuilder builder,
    Map<String, List<Map<String, String>>> groups,
  ) {
    for (final entry in groups.entries) {
      final groupName = entry.key;
      if (!_namespaceMap.containsKey(groupName) || groupName == 'XMP-x') {
        continue;
      }

      final prefix = groupName.split('-').last;
      final groupedValues = <String, List<String>>{};
      for (final item in entry.value) {
        final tag = item['tagname'];
        final content = item['content'];
        if (tag == null || content == null) {
          continue;
        }
        groupedValues.putIfAbsent(tag, () => <String>[]).add(content);
      }

      for (final tagEntry in groupedValues.entries) {
        final values = tagEntry.value;
        final tag = tagEntry.key;
        if (values.length == 1 && !_mustUseChildElement(tag, values.first)) {
          continue;
        }

        builder.element('$prefix:$tag', nest: () {
          if (values.length == 1) {
            builder.text(values.first);
            return;
          }

          builder.element('rdf:Seq', nest: () {
            for (final value in values) {
              builder.element('rdf:li', nest: value);
            }
          });
        });
      }
    }
  }

  bool _mustUseChildElement(String tag, String content) {
    return tag.startsWith('ToneCurve') ||
        tag.contains('Digest') ||
        content.contains(',') ||
        content.contains('\n');
  }
}
