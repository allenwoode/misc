import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:misc/ble/ble_manager.dart';
import 'package:misc/config/app_colors.dart';
import 'package:misc/l10n/app_localizations.dart';
import 'package:misc/widgets/confirm_dialog.dart';
import 'package:misc/wifi_conf_page.dart';

class BleScanPage extends StatefulWidget {
  const BleScanPage({super.key});

  @override
  State<BleScanPage> createState() => _BleScanPageState();
}

class _BleScanPageState extends State<BleScanPage> {
  final BluetoothManager btManager = BluetoothManager();

  List<ScanResult> scanResults = [];
  bool isScanning = false;
  StreamSubscription? scanSubscription;
  StreamSubscription? stateSubscription;
  bool bleOff = false;

  AppLocalizations get _l10n {
    try {
      return AppLocalizations.of(context)!;
    } catch (e) {
      return lookupAppLocalizations(const Locale('zh'));
    }
  }

  @override
  void initState() {
    super.initState();
    _checkBluetoothState();
  }

  Future<void> _checkBluetoothState() async {
    stateSubscription = FlutterBluePlus.adapterState.listen((
      BluetoothAdapterState state,
    ) {
      setState(() {
        bleOff = state != BluetoothAdapterState.on;
      });
    });
  }

  Future<bool> _turnOnBluetooth() async {
    if (Platform.isAndroid) {
      await FlutterBluePlus.turnOn();
      return true;
    } else if (Platform.isIOS) {
      await ConfirmDialog.show(
        context: context,
        title: _l10n.bluetoothRequired,
        message: _l10n.bluetoothRequiredMessage,
      );
    }
    return false;
  }

  Future<void> startScan() async {
    if (bleOff && Platform.isAndroid) {
      final confirmed = await ConfirmDialog.show(
        context: context,
        title: _l10n.bluetoothRequired,
        message: _l10n.bluetoothRequiredMessage,
        confirmText: _l10n.turnOn,
        cancelText: _l10n.cancel,
      );

      if (confirmed == true) {
        await _turnOnBluetooth();
      } else {
        return;
      }
    }

    if (bleOff && Platform.isIOS) {
      await ConfirmDialog.show(
        context: context,
        title: _l10n.bluetoothRequired,
        message: _l10n.bluetoothRequiredMessage,
      );
      return;
    }

    setState(() {
      isScanning = true;
      scanResults.clear();
    });

    try {
      // Check if Bluetooth is supported
      if (await FlutterBluePlus.isSupported == false) {
        throw Exception('Bluetooth not supported');
      }

      // Stop any previous scan
      await FlutterBluePlus.stopScan();

      // Subscribe to scan results
      scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        setState(() {
          // Update scan results, avoiding duplicates
          for (var result in results) {
            final existingIndex = scanResults.indexWhere(
              (r) => r.device.remoteId == result.device.remoteId,
            );
            if (existingIndex >= 0) {
              scanResults[existingIndex] = result;
            } else {
              scanResults.add(result);
            }
          }
          // Sort by RSSI (signal strength) - strongest first
          scanResults.sort((a, b) => b.rssi.compareTo(a.rssi));
        });
      });

      // Start scanning
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidUsesFineLocation: true,
      );

      // Wait for scan to complete
      await Future.delayed(const Duration(seconds: 15));
      await stopScan();
    } catch (e) {
      setState(() {
        isScanning = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_l10n.scanError}: $e')),
        );
      }
    }
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    await scanSubscription?.cancel();
    setState(() {
      isScanning = false;
    });
  }

  Future<void> onDeviceTap(ScanResult result) async {
    // Stop scanning before navigating
    await stopScan();

    // Navigate to WiFi configuration page
    final shouldContinue = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WifiConfPage(device: result.device),
      ),
    );

    // If user wants to continue configuring more devices, restart scan
    if (shouldContinue == false && mounted) {
      await startScan();
    }
  }

  String _getDeviceStatus(ScanResult result) {
    if (result.device.isConnected) {
      return 'Connected';
    }
    return '${result.rssi} dBm';
  }

  Widget _buildDeviceListItem(ScanResult result) {
    final device = result.device;
    final deviceName = device.platformName.isNotEmpty
        ? device.platformName
        : 'Unknown Device';
    final deviceId = device.remoteId.toString();
    final advName = result.advertisementData.advName;
    final isConnectable = result.advertisementData.connectable;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(
          Icons.bluetooth,
          color: result.device.isConnected ? Colors.blue : Colors.grey,
          size: 32,
        ),
        title: Text(
          deviceName,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              deviceId,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
            if (advName.isNotEmpty && advName != deviceName)
              Text(
                advName,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.signal_cellular_alt,
                  size: 14,
                  color: _getSignalColor(result.rssi),
                ),
                const SizedBox(width: 4),
                Text(
                  _getDeviceStatus(result),
                  style: TextStyle(
                    fontSize: 12,
                    color: _getSignalColor(result.rssi),
                  ),
                ),
                if (!isConnectable) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange[100],
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Not connectable',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.orange[900],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => onDeviceTap(result), // device item tap
      ),
    );
  }

  Color _getSignalColor(int rssi) {
    if (rssi >= -60) return Colors.green;
    if (rssi >= -80) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        // leading: IconButton(
        //   icon: const Icon(Icons.arrow_back, color: Colors.black),
        //   onPressed: () => Navigator.pop(context),
        // ),
        title: Text(
          _l10n.scanAzDevices,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        centerTitle: true,
        actions: [
          if (isScanning)
            IconButton(
              icon: const Icon(Icons.stop, color: Colors.red),
              onPressed: stopScan,
            ),
        ],
      ),
      body: Column(
        children: [
          // Status banner
          if (bleOff)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.orange[100],
              child: Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange[900]),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _l10n.pleaseEnableBluetooth,
                      style: TextStyle(
                        color: Colors.orange[900],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Scan button
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isScanning ? null : startScan,
                icon: Icon(isScanning ? Icons.bluetooth_searching : Icons.search),
                label: Text(
                  isScanning ? _l10n.scanning : _l10n.scanAzDevices,
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: AppColors.primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                ),
              ),
            ),
          ),

          // Device count
          if (scanResults.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _l10n.foundAzDevices(scanResults.length),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

          const SizedBox(height: 8),

          // Device list
          Expanded(
            child: scanResults.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isScanning
                              ? Icons.bluetooth_searching
                              : Icons.bluetooth_disabled,
                          size: 64,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isScanning
                              ? _l10n.scanningAzDevices
                              : _l10n.noAzDevices,
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: scanResults.length,
                    itemBuilder: (context, index) {
                      return _buildDeviceListItem(scanResults[index]);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    stopScan();
    stateSubscription?.cancel();
    super.dispose();
  }
}
