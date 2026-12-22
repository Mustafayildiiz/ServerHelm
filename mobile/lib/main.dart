import 'package:flutter/material.dart';

void main() {
  runApp(const ServerHelmApp());
}

/// Root widget. Screens, theme and routing arrive in later work packages.
class ServerHelmApp extends StatelessWidget {
  const ServerHelmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'ServerHelm',
      home: Scaffold(body: Center(child: Text('ServerHelm'))),
    );
  }
}
