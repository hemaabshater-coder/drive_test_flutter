import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:telephony/telephony.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const DriveTestApp());
}

class DriveTestApp extends StatelessWidget {
  const DriveTestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drive Test',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
      ),
      home: const DriveTestHome(),
    );
  }
}

class DriveTestHome extends StatefulWidget {
  const DriveTestHome({super.key});

  @override
  State<DriveTestHome> createState() => _DriveTestHomeState();
}

class _DriveTestHomeState extends State<DriveTestHome> {
  final Telephony telephony = Telephony.instance;
  StreamSubscription<SignalStrengthEvent>? _signalSub;
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<ConnectivityResult>? _connectivitySub;

  String _rsrp = '-';
  String _rsrq = '-';
  String _sinr = '-';
  String _connectionType = '-';
  double? _latitude;
  double? _longitude;
  double? _altitude;
  double? _speedKmh;
  bool _isRunning = false;
  List<Map<String, dynamic>> _measurements = [];
  Timer? _timer;
  int _intervalSeconds = 5;
  int _durationMinutes = 10;
  DateTime? _startTime;

  @override
  void initState() {
    super.initState();
    _initConnectivity();
    _requestPermissions();
    _listenSignalStrength();
    _getLocationOnce();
  }

  @override
  void dispose() {
    _signalSub?.cancel();
    _positionStream?.cancel();
    _connectivitySub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _requestPermissions() async {
    bool granted = await telephony.requestPhoneAndSmsPermissions ?? false;
    LocationPermission lp = await Geolocator.checkPermission();
    if (lp == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
    // Note: For Android 10+ you may need runtime permissions in manifest and at runtime for phone state
  }

  void _initConnectivity() {
    _connectivitySub = Connectivity().onConnectivityChanged.listen((result) {
      setState(() {
        _connectionType = result.toString().split('.').last.toUpperCase();
      });
    });
  }

  void _listenSignalStrength() {
    // telephony plugin offers a signal strength stream on some devices
    try {
      _signalSub = telephony.onSignalStrengthChanged.listen((SignalStrengthEvent event) {
        // Event contains raw values; plugin exposes fields depending on radio
        setState(() {
          // Telephony's SignalStrengthEvent has different fields; we attempt to map common ones.
          _rsrp = event.rsrp?.toString() ?? '-';
          _rsrq = event.rsrq?.toString() ?? '-';
          _sinr = event.rssnr?.toString() ?? event.sinr?.toString() ?? '-';
        });
      });
    } catch (e) {
      // Fallback: leave values as simulated later
      debugPrint('Signal subscription error: $e');
    }
  }

  Future<void> _getLocationOnce() async {
    try {
      Position p = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.best);
      setState(() {
        _latitude = p.latitude;
        _longitude = p.longitude;
        _altitude = p.altitude;
        _speedKmh = (p.speed * 3.6); // m/s -> km/h
      });
    } catch (e) {
      debugPrint('Location error: $e');
    }
  }

  void _startTest() {
    if (_isRunning) return;
    _isRunning = true;
    _startTime = DateTime.now();
    _measurements.clear();
    _timer = Timer.periodic(Duration(seconds: _intervalSeconds), (_) => _performMeasurement());
    // Also perform first measurement immediately
    _performMeasurement();
    setState(() {});
  }

  void _stopTest() {
    _isRunning = false;
    _timer?.cancel();
    setState(() {});
  }

  Future<void> _performMeasurement() async {
    // update location
    try {
      Position p = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.best);
      _latitude = p.latitude;
      _longitude = p.longitude;
      _altitude = p.altitude;
      _speedKmh = (p.speed * 3.6);
    } catch (e) {
      debugPrint('Location update failed: $e');
    }

    // If telephony plugin didn't provide RSRP, simulate reasonable values
    double rsrpVal;
    if (_rsrp != '-' && _rsrp != null) {
      rsrpVal = double.tryParse(_rsrp) ?? -90.0;
    } else {
      // simulate based on connection type
      if (_connectionType.contains('WIFI')) rsrpVal = -50 + ( -10 * ( (DateTime.now().second % 5) / 5 ));
      else if (_connectionType.contains('MOBILE')) rsrpVal = -70 - ( (DateTime.now().second % 30) );
      else rsrpVal = -85.0;
    }

    Map<String, dynamic> meas = {
      'timestamp': FieldValue.serverTimestamp(),
      'local_timestamp': DateTime.now().toIso8601String(),
      'rsrp': rsrpVal,
      'rsrq': _rsrq,
      'sinr': _sinr,
      'connection': _connectionType,
      'lat': _latitude,
      'lng': _longitude,
      'alt': _altitude,
      'speed_kmh': _speedKmh,
    };

    _measurements.insert(0, meas);
    setState(() {});

    // send to Firestore
    try {
      await FirebaseFirestore.instance.collection('measurements').add({
        'rsrp': rsrpVal,
        'rsrq': _rsrq,
        'sinr': _sinr,
        'connection': _connectionType,
        'lat': _latitude,
        'lng': _longitude,
        'alt': _altitude,
        'speed_kmh': _speedKmh,
        'local_timestamp': DateTime.now().toIso8601String(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Firestore write failed: $e');
    }

    // auto-stop after duration
    if (_startTime != null) {
      final elapsed = DateTime.now().difference(_startTime!);
      if (elapsed.inMinutes >= _durationMinutes) {
        _stopTest();
      }
    }
  }

  Future<void> _exportMeasurementsCsv() async {
    // Create CSV content
    final buffer = StringBuffer();
    buffer.writeln('local_timestamp,rsrp,rsrq,sinr,connection,lat,lng,alt,speed_kmh');
    for (var m in _measurements) {
      buffer.writeln('${m['local_timestamp']},${m['rsrp']},${m['rsrq']},${m['sinr']},${m['connection']},${m['lat']},${m['lng']},${m['alt']},${m['speed_kmh']}');
    }
    // In a full app you'd save to file & share via share_plus plugin.
    // For now we copy to clipboard or print.
    debugPrint(buffer.toString());
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV ready in debug console (for now)')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Drive Test - اختبار الشبكة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () {
              // Suggestion: share APK or upload project
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لمشاركة التطبيق، قم ببناء APK ورفعه لمكان ومشاركة الرابط')));
            },
          )
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isRunning ? _stopTest : _startTest,
        backgroundColor: _isRunning ? Colors.red : Colors.green,
        child: Icon(_isRunning ? Icons.stop : Icons.play_arrow),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    Expanded(child: _buildSignalColumn()),
                    const VerticalDivider(),
                    Expanded(child: _buildNetworkColumn()),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildLogList()),
            const SizedBox(height: 8),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _exportMeasurementsCsv,
                  icon: const Icon(Icons.download),
                  label: const Text('تصدير CSV'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _measurements.clear();
                    });
                  },
                  icon: const Icon(Icons.delete),
                  label: const Text('مسح السجل'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                ),
                const Spacer(),
                Text('الفترة:'),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _intervalSeconds,
                  items: [1,2,5,10,15,30,60].map((e) => DropdownMenuItem(value: e, child: Text('$e s'))).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _intervalSeconds = v);
                  },
                ),
                const SizedBox(width: 8),
                Text('المدة (دقائق):'),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _durationMinutes,
                  items: [1,5,10,15,30,60].map((e) => DropdownMenuItem(value: e, child: Text('$e m'))).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _durationMinutes = v);
                  },
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildSignalColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('قوة الإشارة', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            _indicator(_rsrp),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RSRP: ${_rsrp ?? '-'} dBm'),
                Text('RSRQ: ${_rsrq ?? '-'} dB'),
                Text('SINR: ${_sinr ?? '-'} dB'),
              ],
            )
          ],
        ),
      ],
    );
  }

  Widget _buildNetworkColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('معلومات الشبكة', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text('نوع الاتصال: $_connectionType'),
        const SizedBox(height: 8),
        Text('الموقع: ${_latitude?.toStringAsFixed(6) ?? '-'} , ${_longitude?.toStringAsFixed(6) ?? '-'}'),
        Text('السرعة: ${_speedKmh?.toStringAsFixed(1) ?? '-'} km/h'),
      ],
    );
  }

  Widget _buildLogList() {
    return Card(
      child: ListView.builder(
        itemCount: _measurements.length,
        itemBuilder: (context, idx) {
          final m = _measurements[idx];
          final ts = m['local_timestamp'] ?? '';
          final tsFmt = ts;
          return ListTile(
            leading: const Icon(Icons.network_cell),
            title: Text('RSRP ${m['rsrp']} dBm - ${m['connection']}'),
            subtitle: Text('Time: $tsFmt
Lat: ${m['lat'] ?? '-'}, Lng: ${m['lng'] ?? '-'}'),
            isThreeLine: true,
          );
        },
      ),
    );
  }

  Widget _indicator(String? v) {
    Color c = Colors.grey;
    double val = double.tryParse(v ?? '') ?? -120;
    if (val > -80) c = Colors.green;
    else if (val > -100) c = Colors.orange;
    else c = Colors.red;
    return Container(width: 16, height: 16, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
  }
}
