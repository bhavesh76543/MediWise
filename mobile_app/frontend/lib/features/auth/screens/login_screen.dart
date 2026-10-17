import 'package:flutter/material.dart';

import '../../dashboard/screens/dashboard_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const routeName = '/login';

  @override
  Widget build(BuildContext context) {
    Future.microtask(
      () => Navigator.pushReplacementNamed(context, DashboardScreen.routeName),
    );
    return const Scaffold(body: SizedBox.shrink());
  }
}
