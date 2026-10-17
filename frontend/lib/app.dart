import 'package:flutter/material.dart';

import 'features/auth/screens/login_screen.dart';
import 'features/dashboard/screens/dashboard_screen.dart';
import 'features/medicines/screens/medicine_detail_screen.dart';
import 'features/medicines/screens/medicine_form_screen.dart';
import 'features/purchases/screens/invoice_review_screen.dart';
import 'features/purchases/screens/purchase_entry_screen.dart';
import 'features/sales/screens/sale_entry_screen.dart';
import 'features/stock/screens/stock_transactions_screen.dart';

class MediWiseApp extends StatelessWidget {
  const MediWiseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediWise',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF16756A),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
        cardTheme: const CardThemeData(
          margin: EdgeInsets.zero,
          elevation: 0,
        ),
      ),
      initialRoute: DashboardScreen.routeName,
      routes: {
        LoginScreen.routeName: (_) => const LoginScreen(),
        DashboardScreen.routeName: (_) => const DashboardScreen(),
        MedicineDetailScreen.routeName: (_) => const MedicineDetailScreen(),
        MedicineFormScreen.routeName: (_) => const MedicineFormScreen(),
        InvoiceReviewScreen.routeName: (_) => const InvoiceReviewScreen(),
        PurchaseEntryScreen.routeName: (_) => const PurchaseEntryScreen(),
        SaleEntryScreen.routeName: (_) => const SaleEntryScreen(),
        StockTransactionsScreen.routeName: (_) => const StockTransactionsScreen(),
      },
    );
  }
}
