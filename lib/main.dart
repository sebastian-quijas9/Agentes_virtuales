import 'package:flutter/material.dart';

import 'features/office/presentation/office_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Sin bloqueo de orientación: funciona vertical y horizontal.
  runApp(const NexusLabApp());
}

class NexusLabApp extends StatelessWidget {
  const NexusLabApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NEXUS LAB',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF41AAA1),
            brightness: Brightness.dark,
          ),
        ),
        home: const OfficeScreen(),
      );
}
