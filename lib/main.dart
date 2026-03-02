import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const FingerprintApp());
}

class FingerprintApp extends StatelessWidget {
  const FingerprintApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const platform = MethodChannel('com.finger.get/battery');

  // --- DATA STORAGE ---
  final List<String> _enrolledTemplates = [];
  Uint8List? _lastCapturedImage;
  String _status = "Connect scanner to begin";
  bool _isProcessing = false;

  // 1. Initialize Hardware
  Future<void> _initDevice() async {
    setState(() => _isProcessing = true);
    try {
      final int result = await platform.invokeMethod('opendev');
      setState(() {
        _status = (result == 0) ? "Scanner Online" : "Connection Failed";
      });
    } on PlatformException catch (e) {
      setState(() => _status = "Error: ${e.message}");
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  // 2. Enroll Fingerprint
  Future<void> _enrollFinger() async {
    setState(() {
      _isProcessing = true;
      _status = "Place finger on sensor...";
    });

    try {
      final Map<dynamic, dynamic>? result = await platform.invokeMethod('enroll');
      if (result != null) {
        final String template = result['text'];
        final Uint8List image = result['bytes'];

        setState(() {
          _enrolledTemplates.add(template);
          _lastCapturedImage = image;
          _status = "Enrolled! Total: ${_enrolledTemplates.length}";
        });
      }
    } on PlatformException catch (e) {
      setState(() => _status = "Enrollment Failed");
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  // 3. Search / Identify
  Future<void> _searchFinger() async {
    if (_enrolledTemplates.isEmpty) {
      setState(() => _status = "Please enroll a finger first");
      return;
    }

    setState(() {
      _isProcessing = true;
      _status = "Scanning for match...";
    });

    try {
      final Map<dynamic, dynamic>? result = await platform.invokeMethod('search', {
        'fpcharlist': _enrolledTemplates,
        'time': 10000,
      });

      if (result != null) {
        final int matchIndex = result['id'];
        final int score = result['score'];
        _lastCapturedImage = result['bytes'];

        setState(() {
          if (matchIndex != -1) {
            _status = "Match Found: User $matchIndex (Score: $score)";
          } else {
            _status = "Fingerprint not recognized";
          }
        });
      }
    } on PlatformException catch (e) {
      setState(() => _status = "Search Error");
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Fingerprint Terminal"),
        actions: [
          IconButton(
            onPressed: () => setState(() => _enrolledTemplates.clear()),
            icon: const Icon(Icons.delete_sweep),
            tooltip: "Clear Database",
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Scanner Preview Area
            Container(
              width: 200,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.deepPurple, width: 3),
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
              ),
              child: _lastCapturedImage != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.memory(
                        _lastCapturedImage!,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                      ),
                    )
                  : const Center(
                      child: Icon(Icons.fingerprint, size: 100, color: Colors.white24),
                    ),
            ),
            const SizedBox(height: 20),
            Text(_status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            if (_isProcessing) const LinearProgressIndicator(),
            
            const Spacer(),

            // Control Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _actionButton("Init", Icons.power_settings_new, _initDevice),
                _actionButton("Enroll", Icons.person_add, _enrollFinger),
                _actionButton("Search", Icons.manage_search, _searchFinger),
              ],
            ),
            const SizedBox(height: 20),
            
            // Database List
            const Align(alignment: Alignment.centerLeft, child: Text(" Enrolled Database", style: TextStyle(color: Colors.grey))),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: _enrolledTemplates.length,
                itemBuilder: (context, index) {
                  return Card(
                    elevation: 0,
                    color: Colors.deepPurple.withOpacity(0.05),
                    child: ListTile(
                      leading: CircleAvatar(child: Text("$index")),
                      title: Text("User Finger Print $index"),
                      subtitle: Text("${_enrolledTemplates[index].substring(0, 20)}..."),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, size: 20),
                        onPressed: () => setState(() => _enrolledTemplates.removeAt(index)),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton(String label, IconData icon, VoidCallback? action) {
    return ElevatedButton.icon(
      onPressed: _isProcessing ? null : action,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}