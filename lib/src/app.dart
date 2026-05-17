import 'package:flutter/material.dart';

import 'screens/home_page.dart';

class XmpFilterBuilderApp extends StatelessWidget {
  const XmpFilterBuilderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFB66A25),
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'XMP Filter Builder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4EFE6),
        textTheme: Theme.of(context).textTheme.apply(
              bodyColor: const Color(0xFF1F2328),
              displayColor: const Color(0xFF1F2328),
            ),
      ),
      home: const HomePage(),
    );
  }
}
