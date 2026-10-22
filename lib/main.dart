import 'package:flutter/material.dart';

void main() => runApp(const AniSereApp());

class AniSereApp extends StatelessWidget {
  const AniSereApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AniSere',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0F0F1E),
        colorScheme: const ColorScheme.dark(primary: Color(0xFFFF3366)),
      ),
      home: const Scaffold(
        body: Center(
          child: Text(
            'AniSere',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Color(0xFFFF3366),
            ),
          ),
        ),
      ),
    );
  }
}
