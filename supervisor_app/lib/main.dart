import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const PickerSupervisorApp());
}

class PickerSupervisorApp extends StatelessWidget {
  const PickerSupervisorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Picker Supervisor',
      debugShowCheckedModeBanner: false,
      theme: buildSupervisorTheme(),
      home: const DashboardScreen(),
    );
  }
}
