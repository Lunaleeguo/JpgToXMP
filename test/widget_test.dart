import 'package:flutter_test/flutter_test.dart';
import 'package:xmp_filter_builder/src/app.dart';

void main() {
  testWidgets('app renders main title', (WidgetTester tester) async {
    await tester.pumpWidget(const XmpFilterBuilderApp());

    expect(find.text('XMP Filter Builder'), findsOneWidget);
    expect(find.text('提取或重建 XMP 滤镜文件'), findsOneWidget);
  });
}
