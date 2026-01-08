import 'package:flutter/material.dart';
import 'package:misc/ble_scan_page.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      //title: 'BLE WiFi Config',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const BleScanPage(),
    );
  }
}

// class SplashPage extends StatefulWidget {
//   const SplashPage({super.key});

//   @override
//   State<SplashPage> createState() => _SplashPageState();
// }

// class _SplashPageState extends State<SplashPage> {
//   @override
//   void initState() {
//     super.initState();
//     _checkGuideStatus();
//   }

//   Future<void> _checkGuideStatus() async {
//     // Check if guide has been shown before
//     final hasGuideBeenShown = await StorageService.hasGuideBeenShown();

//     if (!mounted) return;

//     // Navigate to appropriate page
//     if (hasGuideBeenShown) {
//       Navigator.of(context).pushReplacement(
//         MaterialPageRoute(builder: (context) => const BleScanPage()),
//       );
//     } else {
//       Navigator.of(context).pushReplacement(
//         MaterialPageRoute(builder: (context) => const GuidePage()),
//       );
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     // Show a simple loading screen while checking
//     return Scaffold(
//       backgroundColor: Colors.white,
//       body: Center(
//         child: CircularProgressIndicator(
//           color: Theme.of(context).colorScheme.primary,
//         ),
//       ),
//     );
//   }
// }
