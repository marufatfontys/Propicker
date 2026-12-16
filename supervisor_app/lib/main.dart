import 'package:flutter/material.dart';

import 'screens/monitor_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const PharmaPickSupervisorApp());
}

class PharmaPickSupervisorApp extends StatelessWidget {
  const PharmaPickSupervisorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PharmaPick Supervisor Monitor',
      debugShowCheckedModeBanner: false,
      theme: buildSupervisorTheme(),
      home: const MonitorScreen(),
    );
  }
}
