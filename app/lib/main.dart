import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api.dart';
import 'screens/welcome.dart';

void main() => runApp(HotelApp(api: Api()));

const deep = Color(0xFF0E3B43);
const orange = Color(0xFFF47B3E);
const mist = Color(0xFFE8F1F0);

class HotelApp extends StatelessWidget {
  const HotelApp({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'בקשות אורחים',
    debugShowCheckedModeBanner: false,
    locale: const Locale('he'),
    supportedLocales: const [Locale('he')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: deep,
        primary: deep,
        secondary: orange,
      ),
      scaffoldBackgroundColor: const Color(0xFFFAFCFB),
      appBarTheme: const AppBarTheme(
        backgroundColor: deep,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: orange,
          foregroundColor: const Color(0xFF0A2A30),
          minimumSize: const Size.fromHeight(54),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
    ),
    home: WelcomeScreen(api: api),
  );
}
