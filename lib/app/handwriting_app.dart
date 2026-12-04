import 'package:flutter/material.dart';

class HandwritingApp extends StatelessWidget {
  const HandwritingApp({super.key});

  @override
  Widget build(BuildContext context) {
    const title = 'Nhận diện chữ viết tay';
    return MaterialApp(
      title: title,
      home: Scaffold(
        appBar: AppBar(title: const Text(title)),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Tính năng viết tay tiếng Việt đang được phát triển.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
