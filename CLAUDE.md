# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a Flutter application for configuring IoT devices via Bluetooth Low Energy (BLE). The app scans for devices with the platform name "ChargingNet", connects to them, and sends WiFi credentials encrypted using TEA (Tiny Encryption Algorithm) for device provisioning.

## Development Commands

### Running the App
```bash
flutter run                    # Run on default device
flutter run -d linux          # Run on Linux
flutter run -d windows        # Run on Windows
flutter run -d chrome         # Run in web browser
flutter run --release         # Run in release mode
```

### Building
```bash
flutter build apk             # Build Android APK
flutter build appbundle       # Build Android App Bundle
flutter build ios             # Build iOS app
flutter build linux           # Build Linux app
flutter build windows         # Build Windows app
flutter build web             # Build web app
```

### Testing
```bash
flutter test                  # Run all tests
flutter test test/widget_test.dart  # Run specific test file
```

### Code Analysis & Quality
```bash
flutter analyze               # Run static analysis
flutter pub get               # Install dependencies
flutter pub upgrade           # Upgrade dependencies
flutter clean                 # Clean build artifacts
```

### Localization
After modifying `.arb` files in `lib/l10n/`:
```bash
flutter gen-l10n             # Regenerate localization files
```

## Architecture

### Core Components

**BLE Communication Layer** (`lib/ble/`)
- `ble_manager.dart`: Manages BLE scanning, connection, and data transmission
  - Scans for devices with specific platform name
  - Handles connection to service UUID `fee7` with characteristics `fec7` (write) and `fec8` (notify)
  - Manages notification subscriptions for device responses
- `tea.dart`: TEA encryption/decryption with hardcoded key "hiflying12345678"
- `frame_createor.dart`: Creates BLE frames from encrypted data (max 17 bytes per frame)
- `response.dart`: Assembles and decrypts multi-frame responses from devices
- `crc.dart`: CRC8 checksum calculation for data integrity

**Main UI**
- `guide_page.dart`: Interactive usage guide (shown on first launch)
  - 6-step walkthrough with visual icons and descriptions
  - Page indicators showing progress through guide
  - "Skip" button to jump directly to BLE scan
  - "Get Started" button on final page
  - Accessible via help button (?) in BLE scan page
  - Guide shown status saved in SharedPreferences - skipped or completed guide won't show again
  - Long-press help button (?) to reset guide status for testing
- `device_connector.dart`: Original single-page app that orchestrates the entire WiFi provisioning flow
  - State management handles: scanning, connecting, sending config, logging
  - Uses `StreamController` for internal status communication between BLE callbacks and UI
- `ble_scan_page.dart`: Standalone BLE scanner page that displays all nearby devices
  - Shows real-time device discovery with RSSI (signal strength)
  - Displays device name, ID, advertisement name, and connection status
  - Help button (?) in app bar to access guide page
  - Automatically navigates to WiFi configuration page when device is tapped
  - Restarts scan if user chooses to configure more devices
- `wifi_conf_page.dart`: WiFi configuration page for a connected BLE device
  - Accepts a `BluetoothDevice` parameter
  - Automatically connects to the device on page load
  - SSID Selection:
    - Dropdown selector showing current WiFi SSID, scanned networks, and previously configured networks
    - WiFi scanning via `wifi_scan` package to discover nearby networks
    - Refresh button to re-scan for WiFi networks
    - Auto-loads saved password when selecting a known SSID
  - Sends encrypted WiFi credentials using the same protocol as device_connector
  - Shows success/retry dialogs with option to configure more devices

**WiFi Provisioning Protocol**
1. Scan for BLE devices with platform name "ChargingNet"
2. Connect to device and discover services/characteristics
3. Build config payload: `[ssid_len][ssid][pwd_len][pwd][userdata_len][userdata][crc8]`
4. Encrypt payload with TEA
5. Split into frames (max 17 bytes payload per frame) with header: `[frame_num][total_frames][data_len][...data]`
6. Send frames repeatedly until receiving "config_success" or "config_fail"
7. Send "config_ack" confirmation 6 times
8. Wait for device response (encrypted JSON frames)

**Localization** (`lib/l10n/`)
- Supports English (`app_en.arb`) and Chinese (`app_zh.arb`)
- Generated files: `app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_zh.dart`
- Access via `AppLocalizations.of(context)!`

**Utilities**
- `services/storage_service.dart`: SharedPreferences wrapper for app preferences
  - WiFi Configuration:
    - `saveWifiConfig(ssid, password)`: Save credentials for an SSID
    - `getWifiConfig(ssid)`: Retrieve saved password for an SSID
    - `getSavedWifiSsids()`: Get list of all saved SSIDs
    - `removeWifiConfig(ssid)`: Remove saved credentials
  - Guide Management:
    - `setGuideShown()`: Mark guide as shown (called when skipped or completed)
    - `hasGuideBeenShown()`: Check if guide has been shown before
    - `resetGuideShown()`: Reset guide status (for testing)
- `widgets/confirm_dialog.dart`: Reusable confirmation dialogs
- `config/app_colors.dart`: Centralized color definitions

### Key Constants
- **TEA Encryption Key**: `"hiflying12345678"` (16 chars minimum)
- **BLE Platform Name**: `"ChargingNet"`
- **BLE Config ACK**: `"config_ack"`
- **Service UUID**: `fee7`
- **Write Characteristic**: `fec7`
- **Notify Characteristic**: `fec8`
- **Frame Size**: Max 17 bytes of data per frame (plus 3-byte header)

### Dependencies
- `flutter_blue_plus`: BLE scanning and communication
- `network_info_plus`: Get current WiFi SSID
- `wifi_scan`: Scan for available WiFi networks
- `permission_handler`: Request location/Bluetooth permissions (required for both BLE and WiFi scanning)
- `shared_preferences`: Persist WiFi credentials locally
- `google_fonts`: Custom fonts
- `intl` + `flutter_localizations`: Internationalization support

## Platform-Specific Notes

### Android
- Requires location permission to scan for BLE devices and get WiFi SSID
- Can programmatically turn on Bluetooth via `FlutterBluePlus.turnOn()`
- Uses `androidUsesFineLocation: true` during scanning

### iOS
- Cannot programmatically enable Bluetooth; shows dialog prompting user to enable in Settings
- WiFi SSID may include quotes that need to be stripped
- Requires location permission granted for `NetworkInfo().getWifiName()`

### Permissions
Ensure proper permissions are configured in platform-specific manifest files for:
- Bluetooth/BLE access
- Location access (required for both BLE scanning and WiFi scanning on Android)
- WiFi information access
- WiFi scanning capabilities (Android: `ACCESS_WIFI_STATE`, `CHANGE_WIFI_STATE`)

## Usage Flow

### App Launch Flow

The app uses a splash screen to check if the guide has been shown before:

1. **First Launch**: Shows `GuidePage` with 6-step walkthrough
2. **Subsequent Launches**: Goes directly to `BleScanPage`
3. **Manual Access**: Help button (?) available in BLE scan page

### Complete WiFi Configuration Flow (Recommended)

```dart
import 'package:misc/ble_scan_page.dart';

// Navigate to scan page - handles entire flow automatically
await Navigator.push(
  context,
  MaterialPageRoute(builder: (context) => const BleScanPage()),
);
// User flow: Scan -> Tap device -> Auto-connect -> Configure WiFi -> Success/Retry
```

### Reset Guide for Testing

```dart
import 'package:misc/services/storage_service.dart';

// Reset guide shown status
await StorageService.resetGuideShown();
// Or: Long-press the help (?) button in BLE scan page
```

### Direct WiFi Configuration (If device is already known)

```dart
import 'package:misc/wifi_conf_page.dart';

// Navigate directly to WiFi configuration with a known device
await Navigator.push(
  context,
  MaterialPageRoute(
    builder: (context) => WifiConfPage(device: myBluetoothDevice),
  ),
);
```

## Testing Strategy

When writing tests:
- Mock `BluetoothManager` for BLE operations
- Test TEA encryption/decryption with known test vectors
- Test frame creation/parsing logic with various data sizes
- Test CRC8 calculation
- Widget tests for `DeviceConnectorPage`, `BleScanPage`, and `WifiConfPage` state transitions
- Test localization string retrieval
- Test navigation flow between BleScanPage and WifiConfPage
