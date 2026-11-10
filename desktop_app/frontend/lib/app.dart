import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/dashboard/screens/dashboard_screen.dart';

class MediWiseApp extends StatelessWidget {
  const MediWiseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediWise Desktop',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF087F72),
          primary: const Color(0xFF087F72),
          surface: Colors.white,
          onSurface: const Color(0xFF242B31),
          outline: const Color(0xFFCBD3D8),
          outlineVariant: const Color(0xFFE5E9EC),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7F9),
        fontFamily: 'Segoe UI',
        textTheme: ThemeData.light().textTheme.apply(
          fontFamily: 'Segoe UI',
          bodyColor: const Color(0xFF242B31),
          displayColor: const Color(0xFF242B31),
        ).copyWith(
          bodyMedium: const TextStyle(fontSize: 14, height: 1.4, letterSpacing: 0),
          bodyLarge: const TextStyle(fontSize: 15, height: 1.4, letterSpacing: 0),
          titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0),
          labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          elevation: 0, scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(fontFamily: 'Segoe UI', fontSize: 20,
            fontWeight: FontWeight.w600, color: Color(0xFF242B31)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true, fillColor: Colors.white, isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          hintStyle: const TextStyle(color: Color(0xFF7C8791), fontSize: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Color(0xFFD9DFE4))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: Color(0xFF087F72), width: 1.5)),
        ),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
          minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        )),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 42), backgroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          side: const BorderSide(color: Color(0xFFD4DCE1)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        )),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.white, selectedColor: const Color(0xFFE0F1EC),
          side: const BorderSide(color: Color(0xFFDDE3E7)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          labelStyle: const TextStyle(fontSize: 13, letterSpacing: 0),
        ),
        listTileTheme: const ListTileThemeData(
          tileColor: Colors.white, contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          titleTextStyle: TextStyle(fontFamily: 'Segoe UI', fontSize: 14,
            fontWeight: FontWeight.w600, color: Color(0xFF242B31)),
          subtitleTextStyle: TextStyle(fontFamily: 'Segoe UI', fontSize: 13,
            height: 1.5, color: Color(0xFF687580)),
        ),
        dividerTheme: const DividerThemeData(color: Color(0xFFE5E9EC), thickness: 1),
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      home: const MedicineHome(),
    );
  }
}
