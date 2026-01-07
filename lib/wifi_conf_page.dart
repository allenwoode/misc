import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:misc/ble/ble_manager.dart';
import 'package:misc/ble/frame_createor.dart';
import 'package:misc/ble/response.dart';
import 'package:misc/ble/tea.dart';
import 'package:misc/config/app_colors.dart';
import 'package:misc/l10n/app_localizations.dart';
import 'package:misc/services/storage_service.dart';
import 'package:misc/widgets/confirm_dialog.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class WifiConfPage extends StatefulWidget {
  final BluetoothDevice device;

  const WifiConfPage({
    super.key,
    required this.device,
  });

  @override
  State<WifiConfPage> createState() => _WifiConfPageState();
}

class _WifiConfPageState extends State<WifiConfPage> {
  static const String TEA_ENCRYPTION_KEY = "hiflying12345678";
  static const String BLE_CONFIG_ACK = "config_ack";

  final BluetoothManager btManager = BluetoothManager();
  final TextEditingController ssidController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final FocusNode ssidFocusNode = FocusNode();
  final FocusNode passwordFocusNode = FocusNode();

  bool isConnecting = false;
  bool isConnected = false;
  bool isSending = false;
  bool obscurePassword = true;
  String statusMessage = '';
  List<String> logs = [];
  String? ssidError;
  String? passwordError;

  final TeaEncryptor _encryptor = TeaEncryptor(TEA_ENCRYPTION_KEY);
  final BleDeviceResponseFrames _responseFrames = BleDeviceResponseFrames();

  final StreamController<String> _statusController =
      StreamController<String>.broadcast();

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
    _connectToDevice();
    _getCurrentSsid();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (statusMessage.isEmpty) {
      setState(() {
        statusMessage = _l10n.connecting;
      });
    }
  }

  Future<void> _getCurrentSsid() async {
    String? currentSSID;

    try {
      if (await Permission.location.isDenied) {
        await Permission.location.request();
      }

      if (await Permission.location.isGranted) {
        final networkInfo = NetworkInfo();
        currentSSID = await networkInfo.getWifiName();

        if (currentSSID != null) {
          currentSSID = currentSSID.replaceAll('"', '');
        }
      }
    } catch (e) {
      return;
    }

    if (currentSSID != null && currentSSID.isNotEmpty) {
      ssidController.text = currentSSID;
      final String? password = await StorageService.getWifiConfig(currentSSID);
      if (password != null && password.isNotEmpty) {
        passwordController.text = password;
      }
    }
  }

  void _addLog(String message) {
    setState(() {
      logs.insert(
        0,
        '${DateTime.now().toString().substring(11, 19)} - $message',
      );
      if (logs.length > 20) logs.removeLast();
    });
  }

  Future<void> _connectToDevice() async {
    setState(() {
      statusMessage = _l10n.connecting;
      isConnecting = true;
    });
    _addLog(_l10n.attemptingConnection(widget.device.platformName));

    bool success = await btManager.connectToDevice(
      widget.device,
      _onNotificationReceived,
    );

    setState(() {
      isConnected = success;
      isConnecting = false;
      statusMessage = success
          ? _l10n.connectedTo(widget.device.platformName)
          : _l10n.connectionFailed;
    });

    if (success) {
      _addLog(_l10n.connectionSuccess);
    } else {
      _addLog(_l10n.connectionFailed);
      if (mounted) {
        await ConfirmDialog.show(
          context: context,
          title: _l10n.failed,
          message: _l10n.connectionFailed,
        );
        Navigator.pop(context);
      }
    }
  }

  Future<void> disconnect() async {
    await btManager.disconnect();
    setState(() {
      isConnected = false;
      statusMessage = _l10n.disconnected;
    });
    _addLog(_l10n.disconnected);
  }

  Future<void> sendWiFiConfig() async {
    if (!isConnected) {
      _addLog(_l10n.errorConnectFirst);
      return;
    }

    final ssid = ssidController.text.trim();
    final password = passwordController.text.trim();

    setState(() {
      ssidError = null;
      passwordError = null;
    });

    if (ssid.isEmpty) {
      setState(() {
        ssidError = _l10n.errorEnterSsid;
      });
      _addLog(_l10n.errorEnterSsid);
      ssidFocusNode.requestFocus();
      return;
    }

    if (password.isEmpty) {
      setState(() {
        passwordError = _l10n.errorEnterPassword;
      });
      _addLog(_l10n.errorEnterPassword);
      passwordFocusNode.requestFocus();
      return;
    }

    setState(() => statusMessage = _l10n.sendingConfig);
    _addLog(_l10n.startSendingWifiConfig);
    _addLog('${_l10n.ssid}: $ssid');
    _addLog('${_l10n.passwordLength}: ${password.length}');

    bool success = false;
    try {
      setState(() => isSending = true);

      await sendConfigFrames(ssid, password);

      await sendConfigAck();

      await waitForDeviceResponse();

      setState(() {
        statusMessage = _l10n.configSentSuccess;
        isSending = false;
      });
      _addLog(_l10n.configSentSuccess);
      StorageService.saveWifiConfig(ssid, password);
      success = true;
    } catch (e) {
      setState(() {
        statusMessage = _l10n.configSentFailed;
        isSending = false;
      });
      _addLog(_l10n.configSentFailed);
      success = false;
    }

    if (!mounted) return;

    if (success) {
      final shouldFinish = await ConfirmDialog.show(
        context: context,
        title: _l10n.success,
        message: _l10n.configSentSuccess,
        cancelText: _l10n.continueConfig,
        confirmText: _l10n.finish,
        confirmButtonColor: Colors.green,
      );

      await disconnect();

      if (shouldFinish == true) {
        Navigator.pop(context, true);
      } else {
        Navigator.pop(context, false);
      }
    } else {
      final shouldRetry = await ConfirmDialog.show(
        context: context,
        title: _l10n.failed,
        message: _l10n.configSentFailed,
        cancelText: _l10n.cancel,
        confirmText: _l10n.retry,
        confirmButtonColor: AppColors.primaryColor,
      );

      if (shouldRetry == true) {
        await sendWiFiConfig();
      }
    }
  }

  Future<bool> sendConfigFrames(
    String ssid,
    String password, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final frames = LinkingRequestFrameCreator.createConfigFrames(
        _encryptor,
        ssid,
        password,
        '',
      );

      final completer = Completer<bool>();
      late StreamSubscription subscription;

      subscription = _statusController.stream.listen((status) {
        if (status == 'config_success') {
          subscription.cancel();
          completer.complete(true);
        } else if (status == 'config_fail') {
          subscription.cancel();
          completer.complete(false);
        }
      });

      bool keepSending = true;
      Future.delayed(timeout, () {
        keepSending = false;
        if (!completer.isCompleted) {
          subscription.cancel();
          completer.complete(false);
        }
      });

      while (keepSending && !completer.isCompleted) {
        for (int i = 0; i < frames.length && keepSending; i++) {
          await btManager.sendData(frames[i]);

          await Future.delayed(const Duration(milliseconds: 500));

          if (completer.isCompleted) {
            keepSending = false;
            break;
          }
        }
      }

      return await completer.future;
    } catch (e) {
      throw Exception('send config failed');
    }
  }

  Future<bool> sendConfigAck({int retries = 6}) async {
    try {
      for (int i = 0; i < retries; i++) {
        await btManager.sendData(
          Uint8List.fromList(utf8.encode(BLE_CONFIG_ACK)),
        );

        await Future.delayed(const Duration(milliseconds: 500));
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> waitForDeviceResponse({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    _addLog(_l10n.waitingForDeviceResponse);
    final completer = Completer<Map<String, dynamic>?>();

    Future.delayed(timeout, () {
      if (!completer.isCompleted) {
        _addLog(_l10n.deviceResponseTimeout);
        completer.completeError(Exception('device response timeout'));
      }
    });

    late StreamSubscription subscription;
    subscription = _statusController.stream.listen((status) {
      if (status.startsWith('device_response:')) {
        final jsonStr = status.substring('device_response:'.length);
        try {
          final response = json.decode(jsonStr) as Map<String, dynamic>;
          completer.complete(response);
        } catch (e) {
          completer.completeError(
            Exception('Failed to parse device response: $e'),
          );
        } finally {
          subscription.cancel();
        }
      }
    });

    return await completer.future;
  }

  void _onNotificationReceived(Uint8List data) {
    try {
      final text = String.fromCharCodes(data).trim();
      _addLog('${_l10n.receivedNotification}: $text');

      if (text.toLowerCase() == 'config_success') {
        _addLog(_l10n.deviceAcceptedConfig);
        _statusController.add('config_success');
        return;
      } else if (text.toLowerCase() == 'config_fail') {
        _addLog(_l10n.deviceRejectedConfig);
        _statusController.add('config_fail');
        return;
      }
    } catch (e) {
      // Not valid text, might be binary data
    }

    if (data.length >= 3) {
      final frameNumber = data[0];
      final totalFrames = data[1];
      final dataLength = data[2];

      if (frameNumber > 0 &&
          frameNumber <= totalFrames &&
          totalFrames > 0 &&
          totalFrames < 100 &&
          dataLength == data.length - 3) {
        _addLog('${_l10n.receivingFrame} $frameNumber/$totalFrames');

        try {
          _responseFrames.addFrame(data);

          if (_responseFrames.isCompleted) {
            final decrypted = _responseFrames.unpackAndDecryptFrames(
              _encryptor,
            );
            final jsonStr = utf8.decode(decrypted, allowMalformed: true).trim();
            _addLog('${_l10n.deviceResponse}: $jsonStr');
            _statusController.add('device_response:$jsonStr');
          }
        } catch (e) {
          _addLog('${_l10n.frameProcessingError}: $e');
        }
      } else {
        _addLog(_l10n.unknownDataFormat);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _l10n.wifiConfig,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        centerTitle: true,
        actions: [
          if (isConnected)
            IconButton(
              icon: const Icon(Icons.bluetooth_disabled, color: Colors.red),
              onPressed: () async {
                await disconnect();
                Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // // Device info
            // Container(
            //   padding: const EdgeInsets.all(12),
            //   decoration: BoxDecoration(
            //     color: Colors.blue[50],
            //     borderRadius: BorderRadius.circular(8),
            //     border: Border.all(color: Colors.blue[200]!),
            //   ),
            //   child: Row(
            //     children: [
            //       Icon(Icons.devices, color: Colors.blue[700]),
            //       const SizedBox(width: 10),
            //       Expanded(
            //         child: Column(
            //           crossAxisAlignment: CrossAxisAlignment.start,
            //           children: [
            //             Text(
            //               widget.device.platformName.isNotEmpty
            //                   ? widget.device.platformName
            //                   : 'Unknown Device',
            //               style: const TextStyle(
            //                 fontSize: 14,
            //                 fontWeight: FontWeight.w500,
            //               ),
            //             ),
            //             Text(
            //               widget.device.remoteId.toString(),
            //               style: TextStyle(
            //                 fontSize: 12,
            //                 color: Colors.grey[600],
            //               ),
            //             ),
            //           ],
            //         ),
            //       ),
            //     ],
            //   ),
            // ),
            // const SizedBox(height: 16),

            // Status display
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isConnected ? Colors.green[100] : Colors.grey[200],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    isConnected
                        ? Icons.bluetooth_connected
                        : Icons.bluetooth_disabled,
                    color: isConnected ? Colors.green : Colors.grey,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      statusMessage,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // WiFi configuration form
            Text(
              _l10n.wifiConfig,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ssidController,
              focusNode: ssidFocusNode,
              decoration: InputDecoration(
                labelText: _l10n.wifiSsid,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.wifi),
                errorText: ssidError,
                errorBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.red, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.red, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              enabled: !isSending,
              onChanged: (value) {
                if (ssidError != null) {
                  setState(() {
                    ssidError = null;
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passwordController,
              focusNode: passwordFocusNode,
              obscureText: obscurePassword,
              decoration: InputDecoration(
                labelText: _l10n.wifiPassword,
                hintText: _l10n.enterWifiPassword,
                prefixIcon: const Icon(Icons.lock),
                errorText: passwordError,
                suffixIcon: IconButton(
                  icon: Icon(
                    obscurePassword ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () {
                    setState(() {
                      obscurePassword = !obscurePassword;
                    });
                  },
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                errorBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.red, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderSide: const BorderSide(color: Colors.red, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              enabled: !isSending,
              onChanged: (value) {
                if (passwordError != null) {
                  setState(() {
                    passwordError = null;
                  });
                }
              },
            ),

            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: (isConnected && !isSending) ? sendWiFiConfig : null,
              icon: isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              label: Text(_l10n.sendConfig),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: AppColors.primaryColor,
                foregroundColor: Colors.white,
              ),
            ),

            const SizedBox(height: 5),
            const Divider(),

            // Logs display
            Text(
              _l10n.logs,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        logs[index],
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    ssidController.dispose();
    passwordController.dispose();
    ssidFocusNode.dispose();
    passwordFocusNode.dispose();
    btManager.disconnect();
    _statusController.close();
    super.dispose();
  }
}
