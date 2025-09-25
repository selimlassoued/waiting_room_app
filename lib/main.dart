import 'package:flutter/material.dart';
import 'package:waiting_room_app/waiting_room_card.dart'; // we'll create this file next

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waiting Room',
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Waiting Room'),
        ),
        body: const Center(
          child: WaitingRoomCard(name: 'John Doe'), // uses our custom widget
        ),
      ),
    );
  }
}
