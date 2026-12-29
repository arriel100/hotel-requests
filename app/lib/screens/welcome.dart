import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import 'login.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.api});

  final Api api;

  void _open(BuildContext context, {required bool staff}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(api: api, staff: staff),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: deep,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.room_service,
                size: 110,
                color: Color(0xFFFFC95C),
              ),
              const SizedBox(height: 20),
              const Text(
                'ברוכים הבאים',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'מבקשים שירות לחדר, בלי להתקשר לקבלה',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFCFE3E1), fontSize: 18),
              ),
              const SizedBox(height: 44),
              FilledButton.icon(
                onPressed: () => _open(context, staff: false),
                icon: const Icon(Icons.luggage),
                label: const Text('אני אורח במלון'),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white),
                  minimumSize: const Size.fromHeight(54),
                  textStyle: const TextStyle(fontSize: 18),
                ),
                onPressed: () => _open(context, staff: true),
                icon: const Icon(Icons.badge),
                label: const Text('אני עובד במלון'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
