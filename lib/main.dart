import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // if you want Firestore later
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:fl_chart/fl_chart.dart';



void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Create a dark blue and red theme for our health app
    final darkBlue = const Color(0xFF0a2351);
    final brightRed = Colors.red;

    return MaterialApp(
      title: 'Health Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: brightRed,
          primary: brightRed,
          primaryContainer: darkBlue,
          brightness: Brightness.light,
        ),
        cardTheme: CardThemeData(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: brightRed,
          primary: brightRed,
          primaryContainer: darkBlue,
          brightness: Brightness.dark,
        ),
        cardTheme: CardThemeData(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      home: const HealthMonitorPage(title: 'Health Monitor'),
    );
  }
}

class HealthMonitorPage extends StatefulWidget {
  const HealthMonitorPage({super.key, required this.title});

  final String title;

  @override
  State<HealthMonitorPage> createState() => _HealthMonitorPageState();
}

class _HealthMonitorPageState extends State<HealthMonitorPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  // Bluetooth state
  bool _isScanning = false;
  List<ScanResult> _scanResults = [];
  BluetoothDevice? _connectedDevice;
  bool _isConnected = false;
  StreamSubscription<List<ScanResult>>? _scanResultsSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;

  // Health data
  int _heartRate = 0;
  double _temperature = 0.0;
  int _spO2 = 0;

  // BLE service and characteristic UUIDs for Arduino Nano 33 BLE
  // These UUIDs need to match what's programmed in your Arduino sketch
  final String SERVICE_UUID = "180D"; // Heart Rate Service
  final String HEART_RATE_CHARACTERISTIC_UUID = "2A37"; // Heart Rate Measurement
  final String TEMPERATURE_SERVICE_UUID = "181A"; // Environmental Sensing Service
  final String TEMPERATURE_CHARACTERISTIC_UUID = "2A6E"; // Temperature Measurement
  final String SPO2_SERVICE_UUID = "180D"; // Custom service for SpO2 (using heart rate service)
  final String SPO2_CHARACTERISTIC_UUID = "2A38"; // Custom characteristic for SpO2

  // Track the notification subscriptions so we can cancel them
  final List<StreamSubscription> _characteristicSubscriptions = [];

  // Animation controller
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // Add new animation controller for scan button
  late AnimationController _scanButtonController;
  late Animation<double> _scanButtonScale;

  // Add animation controller for gradient effect
  late AnimationController _gradientController;
  late Animation<Alignment> _gradientStartAnimation;
  late Animation<Alignment> _gradientEndAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initBluetooth();
    _initAnimations();
    _initScanButtonAnimation();
    _initGradientAnimation();
  }

  void _initAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _animationController.forward();
  }

  void _initScanButtonAnimation() {
    _scanButtonController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _scanButtonScale = Tween<double>(
      begin: 1.0,
      end: 0.95,
    ).animate(CurvedAnimation(
      parent: _scanButtonController,
      curve: Curves.easeInOut,
    ));
  }

  void _initGradientAnimation() {
    _gradientController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );

    _gradientStartAnimation = TweenSequence<Alignment>([
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topLeft,
          end: Alignment.topRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topRight,
          end: Alignment.bottomRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomRight,
          end: Alignment.bottomLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomLeft,
          end: Alignment.topLeft,
        ),
        weight: 1,
      ),
    ]).animate(_gradientController);

    _gradientEndAnimation = TweenSequence<Alignment>([
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomRight,
          end: Alignment.bottomLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomLeft,
          end: Alignment.topLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topLeft,
          end: Alignment.topRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topRight,
          end: Alignment.bottomRight,
        ),
        weight: 1,
      ),
    ]).animate(_gradientController);

    _gradientController.repeat();
  }

  void _initBluetooth() async {
    // Set configurations for better stability
    if (Platform.isAndroid) {
      // Optimize Flutter's surface handling on Android
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }

    // We'll request permissions when actually needed, not at startup

    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((state) {
      if (state == BluetoothAdapterState.on) {
        // Bluetooth is on, we can scan
      } else if (state == BluetoothAdapterState.off) {
        // Bluetooth is off, show dialog to turn it on
        _showEnableBluetoothDialog();
        if (_isScanning) {
          _stopScan();
        }
      } else {
        if (_isScanning) {
          _stopScan();
        }
      }
    }, onError: (error) {
      print("Bluetooth adapter state error: $error");
    });

    // Check initial Bluetooth state
    try {
      final initialState = await FlutterBluePlus.adapterState.first;
      if (initialState != BluetoothAdapterState.on) {
        _showEnableBluetoothDialog();
      }
    } catch (e) {
      print("Error checking initial Bluetooth state: $e");
    }
  }

  void _showEnableBluetoothDialog() {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bluetooth_disabled,
                color: Colors.blue,
              ),
              const SizedBox(width: 12),
              const Flexible(
                child: Text(
                  'Bluetooth is Off',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: const Text(
            'Health monitoring requires Bluetooth to connect to your devices. Please enable Bluetooth to continue.',
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('CANCEL'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            FilledButton(
              child: const Text('ENABLE BLUETOOTH'),
              onPressed: () {
                Navigator.of(context).pop();
                _openBluetoothSettings();
              },
            ),
          ],
        );
      },
    );
  }

  void _openBluetoothSettings() async {
    // Different implementations for Android and iOS
    if (Theme.of(context).platform == TargetPlatform.android) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (e) {
        print("Error turning on Bluetooth: $e");
        // On some devices, we need to open settings manually
        openAppSettings();
      }
    } else {
      openAppSettings();
    }
  }

  // Function to handle all permission requests before scanning
  Future<bool> _requestPermissions() async {
    if (!Platform.isAndroid) {
      return true; // On iOS and other platforms, we don't need to do these checks
    }

    print("Requesting all required permissions for Android...");

    // Check Bluetooth adapter state first
    final btState = await FlutterBluePlus.adapterState.first;
    if (btState != BluetoothAdapterState.on) {
      print("Bluetooth is not enabled");
      _showEnableBluetoothDialog();
      return false;
    }

    // Check if location services are enabled - this is crucial for scanning
    bool locationEnabled = false;
    try {
      locationEnabled = await Geolocator.isLocationServiceEnabled();
      print("Location services enabled: $locationEnabled");

      if (!locationEnabled) {
        print("Location services not enabled");
        await _showLocationServiceEnableDialog();
        return false;
      }
    } catch (e) {
      print("Error checking location services: $e");
      // If we can't check, we'll still try to request permissions
    }

    // Request standard permissions
    Map<Permission, PermissionStatus> statuses = await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();

    print("Permission statuses: $statuses");

    // Check location permission status
    if (statuses[Permission.location] != PermissionStatus.granted) {
      print("Location permission not granted");
      return false;
    }

    // Double-check with Geolocator as well (more reliable for location)
    try {
      LocationPermission geoPermission = await Geolocator.checkPermission();
      print("Geolocator permission status: $geoPermission");

      if (geoPermission == LocationPermission.denied) {
        // Try to request with Geolocator too
        geoPermission = await Geolocator.requestPermission();
        print("After request, Geolocator permission: $geoPermission");

        if (geoPermission == LocationPermission.denied) {
          print("Location permission denied via Geolocator");
          return false;
        }
      }

      if (geoPermission == LocationPermission.deniedForever) {
        print("Location permission permanently denied");
        _showPermanentlyDeniedDialog();
        return false;
      }
    } catch (e) {
      print("Error with Geolocator permission check: $e");
      // Continue anyway, we already checked with the Permission handler
    }

    // All permissions are granted
    print("All required permissions granted");
    return true;
  }

  // New improved scan function
  void _startScan() async {
    print("Scan button pressed - starting scan process");

    // Animate the button
    _scanButtonController.forward().then((_) {
      _scanButtonController.reverse();
    });

    try {
      // First request all required permissions
      bool permissionsGranted = await _requestPermissions();
      if (!permissionsGranted) {
        print("Required permissions not granted");
        return;
      }

      print("Starting Bluetooth scan");
      setState(() {
        _scanResults = [];
        _isScanning = true;
      });

      // Stop any previous scan
      try {
        await FlutterBluePlus.stopScan();
      } catch (e) {
        print("Error stopping previous scan: $e");
        // Continue anyway
      }

      // Start scanning with low latency mode for better results
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
        androidScanMode: AndroidScanMode.lowLatency,
      );

      _scanResultsSubscription = FlutterBluePlus.scanResults.listen(
              (results) {
            print("Scan results received: ${results.length} devices");
            setState(() {
              _scanResults = results;
            });
          },
          onError: (e) {
            print("Scan subscription error: $e");
            setState(() {
              _isScanning = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Scan error: ${e.toString()}'),
                duration: const Duration(seconds: 3),
              ),
            );
          }
      );

      FlutterBluePlus.isScanning.listen((isScanning) {
        print("Scan status changed: isScanning = $isScanning");
        if (!isScanning) {
          setState(() {
            _isScanning = false;
          });

          // Show message if no devices found after scan completes
          if (_scanResults.isEmpty) {
            print("No devices found after scan");
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No Bluetooth devices found nearby. Please ensure devices are turned on and in range.'),
                duration: Duration(seconds: 4),
              ),
            );
          }
        }
      });
    } catch (e) {
      print("Error in scan process: $e");
      setState(() {
        _isScanning = false;
      });

      // Show appropriate error message
      String errorMsg = e.toString();
      String userMessage = 'Error starting scan';

      if (errorMsg.toLowerCase().contains('location')) {
        userMessage = 'Location services required for Bluetooth scanning';
      } else if (errorMsg.toLowerCase().contains('permission')) {
        userMessage = 'Permission required for Bluetooth scanning';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userMessage),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _stopScan() {
    print("Stopping Bluetooth scan");
    try {
      FlutterBluePlus.stopScan();
    } catch (e) {
      print("Error stopping scan: $e");
    }

    // Ensure we update UI state even if the stop command fails
    setState(() {
      _isScanning = false;
    });

    // Cancel subscription to avoid memory leaks
    _scanResultsSubscription?.cancel();
  }

  void _processServices(List<BluetoothService> services) {
    print("Processing ${services.length} services");

    // Clear any existing subscriptions
    for (var subscription in _characteristicSubscriptions) {
      subscription.cancel();
    }
    _characteristicSubscriptions.clear();

    // Look for our specific services
    for (BluetoothService service in services) {
      print("Service: ${service.uuid}");

      // Heart Rate Service - where our combined data is sent
      if (service.uuid.toString().toUpperCase().contains(SERVICE_UUID)) {
        _processHeartRateService(service);
      }

      // Search all characteristics in all services
      _searchAllCharacteristics(service);
    }
  }

  void _searchAllCharacteristics(BluetoothService service) {
    // Search all characteristics in case the service UUIDs don't match
    for (BluetoothCharacteristic characteristic in service.characteristics) {
      String uuid = characteristic.uuid.toString().toUpperCase();
      print("Characteristic: $uuid");

      // Look for any characteristic that could contain our data
      if (uuid.contains(HEART_RATE_CHARACTERISTIC_UUID)) {
        _subscribeToDataCharacteristic(characteristic);
      }
    }
  }

  void _processHeartRateService(BluetoothService service) {
    print("Found Heart Rate Service");

    for (BluetoothCharacteristic characteristic in service.characteristics) {
      // Find the characteristic that contains our combined data
      if (characteristic.uuid.toString().toUpperCase().contains(HEART_RATE_CHARACTERISTIC_UUID)) {
        _subscribeToDataCharacteristic(characteristic);
      }
    }
  }

  void _subscribeToDataCharacteristic(BluetoothCharacteristic characteristic) {
    print("Subscribing to combined data characteristic");

    // Enable notifications
    _enableNotifications(characteristic).then((success) {
      if (success) {
        // Listen for data updates
        final subscription = characteristic.onValueReceived.listen((value) {
          // Convert the bytes to a string
          String dataString = String.fromCharCodes(value);
          print("Received data string: $dataString");

          // Parse the combined data string
          _parseCombinedDataString(dataString);
        });

        _characteristicSubscriptions.add(subscription);
      }
    });
  }

void _parseCombinedDataString(String dataString) {
  try {
    // Heart Rate
    RegExp hrRegex = RegExp(r'HR:(-?\d+)');
    final hrMatch = hrRegex.firstMatch(dataString);
    if (hrMatch != null) {
      int hr = int.tryParse(hrMatch.group(1) ?? "-1") ?? -1;
      if (hr > 0) {
        setState(() {
          _heartRate = hr;
        });
      }
    }

    // SpO2
    RegExp spo2Regex = RegExp(r'SpO2:(-?\d+)');
    final spo2Match = spo2Regex.firstMatch(dataString);
    if (spo2Match != null) {
      int spo2 = int.tryParse(spo2Match.group(1) ?? "-1") ?? -1;
      if (spo2 > 0) {
        setState(() {
          _spO2 = spo2;
        });
      }
    }

    // Temperature T1
    RegExp t1Regex = RegExp(r'T1:(-?\d+\.\d+)');
    final t1Match = t1Regex.firstMatch(dataString);
    if (t1Match != null) {
      double temp = double.tryParse(t1Match.group(1) ?? "0.0") ?? 0.0;
      if (temp > 0) {
        setState(() {
          _temperature = temp;
        });
      }
    }

    // **Send updated data to Firebase**
    sendHealthData(_heartRate, _temperature, _spO2);

  } catch (e) {
    print("Error parsing data string: $e");
  }
}

Future<void> sendHealthData(int heartRate, double temperature, int spO2) async {
  try {
    final patientDoc = FirebaseFirestore.instance.collection('patients').doc('patient_1');
    final timestamp = FieldValue.serverTimestamp();
    
    final data = {
      'heartRate': heartRate,
      'temperature': temperature,
      'spO2': spO2,
      'timestamp': timestamp,
    };

    // Store in a sub-collection 'readings' to keep a history for analytics and charts
    await patientDoc.collection('readings').add(data);
    
    // Also update the latest status on the main patient document for real-time monitoring
    await patientDoc.set(data, SetOptions(merge: true));

    print("Data point recorded for analytics: HR=$heartRate, Temp=$temperature, SpO2=$spO2");
  } catch (e) {
    print("Error sending data to Firebase: $e");
  }
}

  Future<bool> _enableNotifications(BluetoothCharacteristic characteristic) async {
    try {
      // Check if the characteristic has notify property
      if (!characteristic.properties.notify) {
        print("Characteristic doesn't support notifications");
        return false;
      }

      // Enable notifications
      await characteristic.setNotifyValue(true);
      print("Notifications enabled for ${characteristic.uuid}");
      return true;
    } catch (e) {
      print("Error enabling notifications: $e");
      return false;
    }
  }

  void _connectToDevice(BluetoothDevice device) async {
    try {
      print("Connecting to device: ${device.name}");
      setState(() {
        _connectedDevice = device;
      });

      // Stop scanning during connection attempt
      if (_isScanning) {
        _stopScan();
      }

      await device.connect(
        timeout: const Duration(seconds: 15),
        autoConnect: false,
        license: License.free      );

      print("Connected to device: ${device.name}");
      setState(() {
        _isConnected = true;
      });

      print("Discovering services...");
      List<BluetoothService> services = await device.discoverServices();
      print("Services discovered: ${services.length}");
      _processServices(services);
    } catch (e) {
      print("Connection error: $e");
      setState(() {
        _isConnected = false;
        _connectedDevice = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to connect: $e'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _disconnect() async {
    // Cancel all characteristic subscriptions
    for (var subscription in _characteristicSubscriptions) {
      subscription.cancel();
    }
    _characteristicSubscriptions.clear();

    if (_connectedDevice != null) {
      try {
        await _connectedDevice!.disconnect();
        print("Disconnected from device");
      } catch (e) {
        print("Error disconnecting: $e");
      } finally {
        // Ensure we update state even if disconnect fails
        setState(() {
          _connectedDevice = null;
          _isConnected = false;
          _heartRate = 0;
          _temperature = 0.0;
          _spO2 = 0;
        });
      }
    }
  }

  @override
  void dispose() {
    // Cancel all characteristic subscriptions
    for (var subscription in _characteristicSubscriptions) {
      subscription.cancel();
    }
    _characteristicSubscriptions.clear();

    WidgetsBinding.instance.removeObserver(this);
    _cleanupResources();
    _gradientController.dispose();
    super.dispose();
  }

  void _cleanupResources() {
    // Clean up all resources
    _scanResultsSubscription?.cancel();
    _adapterStateSubscription?.cancel();
    _animationController.dispose();
    _scanButtonController.dispose();
    _disconnect();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    print("App lifecycle state changed to: $state");

    // Handle app lifecycle changes
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      // App is in background or being killed
        if (_isScanning) {
          print("App going to background, stopping scan");
          _stopScan();
        }
        break;
      case AppLifecycleState.resumed:
      // App is in foreground
        print("App resumed, reinitializing Bluetooth if needed");
        _checkBluetoothState();
        break;
      default:
        break;
    }
  }

  void _checkBluetoothState() async {
    try {
      final state = await FlutterBluePlus.adapterState.first;
      if (state != BluetoothAdapterState.on) {
        setState(() {
          _isConnected = false;
          _connectedDevice = null;
        });
      } else if (_connectedDevice != null) {
        // Check if we're still connected
        final isConnected = _connectedDevice!.isConnected;
        if (!isConnected) {
          setState(() {
            _isConnected = false;
            _connectedDevice = null;
          });
        }
      }
    } catch (e) {
      print("Error checking Bluetooth state: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0a2351), // Dark blue background
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Modern heart icon with gradient
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: [const Color(0xFFff3b5c), const Color(0xFFff5c7c)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ).createShader(bounds),
              child: const Icon(
                Icons.favorite,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                widget.title,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 22,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.analytics_outlined, color: Colors.white),
            tooltip: 'View Analytics',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AnalyticsPage(patientId: 'patient_1')),
            ),
          ),
        ],
        elevation: 0,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colorScheme.primaryContainer,
              colorScheme.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: SlideTransition(
                position: _slideAnimation,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildConnectionStatusCard(colorScheme),
                      const SizedBox(height: 16),
                      _buildHealthDataCard(colorScheme),
                      const SizedBox(height: 16),
                      if (_isScanning || _scanResults.isNotEmpty)
                        _buildDeviceListCard(colorScheme)
                      else
                        _buildScanButton(colorScheme),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: _isScanning || _scanResults.isNotEmpty ? _buildFloatingActionButton(colorScheme) : null,
    );
  }

  Widget _buildConnectionStatusCard(ColorScheme colorScheme) {
    return Card(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              _isConnected ? colorScheme.primaryContainer : colorScheme.errorContainer,
              _isConnected ? colorScheme.primary.withOpacity(0.7) : colorScheme.error.withOpacity(0.7),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Connection Status',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: _isConnected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onErrorContainer,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    _isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                    color: _isConnected
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onErrorContainer,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _isConnected ? 'Connected' : 'No connection',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: _isConnected
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onErrorContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (_connectedDevice != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Device: ${_connectedDevice!.name.isNotEmpty ? _connectedDevice!.name : _connectedDevice!.id.id}',
                  style: TextStyle(
                    color: _isConnected
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onErrorContainer,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHealthDataCard(ColorScheme colorScheme) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Health Data',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 16),
            // First row of cards
            Row(
              children: [
                Expanded(
                  child: _buildHealthMetricCard(
                    title: 'Heart Rate',
                    value: _isConnected ? '$_heartRate bpm' : '-',
                    icon: Icons.favorite,
                    color: Colors.red,
                    colorScheme: colorScheme,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildHealthMetricCard(
                    title: 'Temperature',
                    value: _isConnected ? '${_temperature.toStringAsFixed(1)} °C' : '-',
                    icon: Icons.thermostat,
                    color: Colors.orange,
                    colorScheme: colorScheme,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Second row of cards
            Row(
              children: [
                Expanded(
                  child: _buildHealthMetricCard(
                    title: 'SpO₂',
                    value: _isConnected ? '$_spO2 %' : '-',
                    icon: Icons.opacity,
                    color: Colors.blue,
                    colorScheme: colorScheme,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildHealthMetricCard(
                    title: 'Status',
                    value: _isConnected ? 'Normal' : '-',
                    icon: Icons.health_and_safety,
                    color: Colors.green,
                    colorScheme: colorScheme,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHealthMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required ColorScheme colorScheme,
  }) {
    // Create an enhanced icon when it's the heart icon
    Widget iconWidget = icon == Icons.favorite
        ? ShaderMask(
      shaderCallback: (bounds) => LinearGradient(
        colors: [const Color(0xFFff3b5c), const Color(0xFFff5c7c)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(bounds),
      child: Icon(
        icon,
        size: 32,
        color: Colors.white,
      ),
    )
        : Icon(icon, size: 32, color: color);

    return AnimatedBuilder(
      animation: _gradientController,
      builder: (context, child) {
        return Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            height: 140, // Fixed height to ensure consistency
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: _gradientStartAnimation.value,
                end: _gradientEndAnimation.value,
                colors: [
                  color.withOpacity(0.2),
                  color.withOpacity(0.05),
                  color.withOpacity(0.15),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.1),
                  blurRadius: 5,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: child,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconWidget,
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanButton(ColorScheme colorScheme) {
    return Container(
      height: 250,
      alignment: Alignment.center,
      child: ScaleTransition(
        scale: _scanButtonScale,
        child: Container(
          width: 180,
          height: 180,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colorScheme.primary,
                colorScheme.primaryContainer,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: colorScheme.primary.withOpacity(0.3),
                blurRadius: 15,
                spreadRadius: 5,
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _startScan,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bluetooth_searching,
                    size: 48,
                    color: colorScheme.onPrimary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Start Scan',
                    style: TextStyle(
                      color: colorScheme.onPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceListCard(ColorScheme colorScheme) {
    return SizedBox(
      height: 300,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Available Devices',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  if (_isScanning)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: _scanResults.isEmpty
                      ? Center(
                    child: Text(
                      _isScanning ? 'Searching for devices...' : 'No devices found',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 16,
                      ),
                    ),
                  )
                      : ListView.builder(
                    itemCount: _scanResults.length,
                    itemBuilder: (context, index) {
                      final result = _scanResults[index];
                      final device = result.device;
                      return AnimatedSlide(
                        offset: Offset(0, 0),
                        duration: Duration(milliseconds: 200 + (index * 100)),
                        child: Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.bluetooth,
                                color: colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              device.name.isNotEmpty ? device.name : 'Unknown Device',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Text(
                              device.id.id,
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            trailing: ElevatedButton(
                              onPressed: () => _connectToDevice(device),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colorScheme.primaryContainer,
                                foregroundColor: colorScheme.onPrimaryContainer,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                              ),
                              child: const Text(
                                'Connect',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingActionButton(ColorScheme colorScheme) {
    return FloatingActionButton.extended(
      onPressed: () {
        print("FAB pressed");
        _isConnected ? _disconnect() : (_isScanning ? _stopScan : _startScan());
      },
      backgroundColor: _isConnected ? colorScheme.errorContainer : colorScheme.primaryContainer,
      foregroundColor: _isConnected ? colorScheme.onErrorContainer : colorScheme.onPrimaryContainer,
      icon: Icon(_isConnected
          ? Icons.bluetooth_disabled
          : (_isScanning ? Icons.stop : Icons.bluetooth_searching)
      ),
      label: Text(_isConnected
          ? 'Disconnect'
          : (_isScanning ? 'Stop Scan' : 'Scan')
      ),
    );
  }

  // Show dialog to enable location services
  Future<void> _showLocationServiceEnableDialog() async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(
                Icons.location_off,
                color: Colors.blue,
              ),
              SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Location Required',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: const Text(
            'Android requires location services to be enabled for Bluetooth scanning to work. Please enable location services to continue.',
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('CANCEL'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            FilledButton(
              child: const Text('OPEN SETTINGS'),
              onPressed: () {
                Navigator.of(context).pop();
                Geolocator.openLocationSettings();
              },
            ),
          ],
        );
      },
    );
  }

  // Show dialog when location permission is permanently denied
  void _showPermanentlyDeniedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(
                Icons.location_disabled,
                color: Colors.red,
              ),
              SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Permission Required',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: const Text(
            'Location permission was permanently denied. Android requires this permission for Bluetooth scanning. Please enable it in app settings.',
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('CANCEL'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            FilledButton(
              child: const Text('OPEN SETTINGS'),
              onPressed: () {
                Navigator.of(context).pop();
                Geolocator.openAppSettings();
              },
            ),
          ],
        );
      },
    );
  }
}

class AnalyticsPage extends StatelessWidget {
  final String patientId;
  const AnalyticsPage({super.key, required this.patientId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Analytics', style: TextStyle(color: Colors.white)),
        backgroundColor: const Color(0xFF0a2351),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('patients')
            .doc(patientId)
            .collection('readings')
            .orderBy('timestamp', descending: true)
            .limit(20)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          
          final docs = snapshot.data!.docs.reversed.toList();
          
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildHistoryChart(
                title: 'Heart Rate History',
                data: docs,
                field: 'heartRate',
                color: Colors.red,
                minY: 40,
                maxY: 180,
                unit: 'bpm',
              ),
              const SizedBox(height: 20),
              _buildHistoryChart(
                title: 'Temperature History',
                data: docs,
                field: 'temperature',
                color: Colors.orange,
                minY: 30,
                maxY: 45,
                unit: '°C',
                isDecimal: true,
              ),
              const SizedBox(height: 20),
              _buildHistoryChart(
                title: 'SpO₂ History',
                data: docs,
                field: 'spO2',
                color: Colors.blue,
                minY: 70,
                maxY: 100,
                unit: '%',
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHistoryChart({
    required String title,
    required List<QueryDocumentSnapshot> data,
    required String field,
    required Color color,
    required double minY,
    required double maxY,
    required String unit,
    bool isDecimal = false,
  }) {
    List<FlSpot> spots = [];
    for (int i = 0; i < data.length; i++) {
      final val = (data[i].data() as Map<String, dynamic>)[field];
      if (val != null) {
        spots.add(FlSpot(i.toDouble(), val.toDouble()));
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  minY: minY,
                  maxY: maxY,
                  gridData: const FlGridData(show: true, drawVerticalLine: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) => Text(
                          isDecimal ? value.toStringAsFixed(1) : value.toInt().toString(),
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: color,
                      barWidth: 3,
                      dotData: FlDotData(show: spots.length < 10),
                      belowBarData: BarAreaData(show: true, color: color.withOpacity(0.1)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}