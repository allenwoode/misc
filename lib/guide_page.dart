import 'package:flutter/material.dart';
import 'package:misc/ble_scan_page.dart';
import 'package:misc/config/app_colors.dart';
import 'package:misc/services/storage_service.dart';

class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<GuideStep> _steps = [
    GuideStep(
      icon: Icons.bluetooth_searching,
      title: 'Step 1: Scan for Devices',
      description:
          'Tap the scan button to discover nearby BLE devices. Make sure Bluetooth is enabled on your phone.',
      iconColor: Colors.blue,
    ),
    GuideStep(
      icon: Icons.devices,
      title: 'Step 2: Select Device',
      description:
          'Choose your device from the list. The app will automatically connect to it.',
      iconColor: Colors.green,
    ),
    GuideStep(
      icon: Icons.wifi_find,
      title: 'Step 3: Scan WiFi Networks',
      description:
          'The app will automatically scan for nearby WiFi networks. You can also tap the refresh button to scan again.',
      iconColor: Colors.orange,
    ),
    GuideStep(
      icon: Icons.wifi_password,
      title: 'Step 4: Enter Password',
      description:
          'Select your WiFi network from the dropdown and enter the password. Previously saved passwords will be auto-filled.',
      iconColor: Colors.purple,
    ),
    GuideStep(
      icon: Icons.send,
      title: 'Step 5: Send Configuration',
      description:
          'Tap "Send Config" to transmit the WiFi credentials to your device. The device will connect to the WiFi network.',
      iconColor: Colors.teal,
    ),
    GuideStep(
      icon: Icons.check_circle,
      title: 'Done!',
      description:
          'Your device is now configured! You can choose to configure more devices or finish.',
      iconColor: Colors.green,
    ),
  ];

  void _nextPage() {
    if (_currentPage < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _skipToScan() async {
    // Mark guide as shown
    await StorageService.setGuideShown();

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const BleScanPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'How to Use',
          style: TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _skipToScan,
            child: Text(
              'Skip',
              style: TextStyle(
                color: AppColors.primaryColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Page indicator
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _steps.length,
                (index) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _currentPage == index ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? AppColors.primaryColor
                        : Colors.grey[300],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),

          // Content
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (index) {
                setState(() {
                  _currentPage = index;
                });
              },
              itemCount: _steps.length,
              itemBuilder: (context, index) {
                return _buildStepPage(_steps[index]);
              },
            ),
          ),

          // Navigation buttons
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Previous button
                if (_currentPage > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _previousPage,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: AppColors.primaryColor),
                      ),
                      child: const Text('Previous'),
                    ),
                  ),
                if (_currentPage > 0) const SizedBox(width: 16),

                // Next/Get Started button
                Expanded(
                  flex: _currentPage == 0 ? 1 : 1,
                  child: ElevatedButton(
                    onPressed: _currentPage < _steps.length - 1
                        ? _nextPage
                        : _skipToScan,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: AppColors.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(
                      _currentPage < _steps.length - 1
                          ? 'Next'
                          : 'Get Started',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepPage(GuideStep step) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 40),

          // Icon
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: step.iconColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              step.icon,
              size: 60,
              color: step.iconColor,
            ),
          ),

          const SizedBox(height: 40),

          // Title
          Text(
            step.title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 20),

          // Description
          Text(
            step.description,
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[700],
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 40),

          // Additional visual hints
          if (step.icon == Icons.bluetooth_searching)
            _buildVisualHint(
              Icons.bluetooth,
              'Enable Bluetooth',
              'Make sure Bluetooth is turned on',
            ),
          if (step.icon == Icons.wifi_find)
            _buildVisualHint(
              Icons.location_on,
              'Location Permission',
              'Required for WiFi scanning',
            ),
          if (step.icon == Icons.send)
            _buildVisualHint(
              Icons.lock,
              'Encrypted',
              'Credentials are encrypted before sending',
            ),
        ],
      ),
    );
  }

  Widget _buildVisualHint(IconData icon, String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue[100]!),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.blue[700], size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.blue[900],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blue[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
}

class GuideStep {
  final IconData icon;
  final String title;
  final String description;
  final Color iconColor;

  GuideStep({
    required this.icon,
    required this.title,
    required this.description,
    required this.iconColor,
  });
}
