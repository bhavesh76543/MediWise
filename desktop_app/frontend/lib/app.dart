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
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006E62)),
        scaffoldBackgroundColor: const Color(0xFFF7F9F8),
      ),
      home: const MedicineHome(),
    );
  }
}
