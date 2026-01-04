import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// --- Data Models ---
class ConnectionDetails {
  final String peerDeviceName;
  ConnectionDetails({required this.peerDeviceName});
}

class Message {
  final String text;
  final bool isSentByMe;
  Message({required this.text, required this.isSentByMe});
}

// --- Singleton Service for Networking & State ---
class ConnectionService {
  static final ConnectionService _instance = ConnectionService._internal();
  factory ConnectionService() => _instance;
  ConnectionService._internal();

  final ValueNotifier<ConnectionDetails?> connectionNotifier = ValueNotifier(null);
  final StreamController<Message> _messageStreamController = StreamController.broadcast();

  WebSocketChannel? _channel;
  HttpServer? _server;
  StreamSubscription? _serverSubscription;

  bool get isConnected => connectionNotifier.value != null;
  String? get connectedDeviceName => connectionNotifier.value?.peerDeviceName;
  Stream<Message> get messages => _messageStreamController.stream;

  // Client role: Connect to a server
  Future<void> connect(String url) async {
    try {
      final uri = Uri.parse(url);
      _channel = IOWebSocketChannel.connect(uri);
      _listenToChannel();

      // Simple handshake: send own device name
      _channel!.sink.add(jsonEncode({'type': 'handshake', 'deviceName': 'ClientDevice-Beta'}));
    } catch (e) {
      log('Failed to connect: $e');
      throw Exception('Invalid QR code or failed to connect');
    }
  }

  // Server role: Start a server and return the address for the QR code
  Future<String> startServer() async {
    await disconnect(); // Ensure any old connection is closed
    final host = await _getIpAddress();
    _server = await HttpServer.bind(host, 0); // 0 lets the OS pick a free port
    log('Server started on ${host}:${_server!.port}');

    _serverSubscription = _server!.listen((HttpRequest request) {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        WebSocketTransformer.upgrade(request).then((WebSocket websocket) {
          _channel = IOWebSocketChannel(websocket);
          log('Client connected!');
          _listenToChannel();
        });
      }
    });

    return 'ws://${host}:${_server!.port}';
  }

  void _listenToChannel() {
    _channel?.stream.listen((data) {
      try {
        final decoded = jsonDecode(data);

        if (decoded['type'] == 'handshake') {
          connectionNotifier.value = ConnectionDetails(peerDeviceName: decoded['deviceName']);
          // Respond to handshake
          _channel!.sink.add(jsonEncode({'type': 'handshake_ack', 'deviceName': 'ServerDevice-Alpha'}));
        } else if (decoded['type'] == 'handshake_ack') {
          connectionNotifier.value = ConnectionDetails(peerDeviceName: decoded['deviceName']);
        } else if (decoded['type'] == 'message') {
          _messageStreamController.add(Message(text: decoded['text'], isSentByMe: false));
        }
      } catch (e) {
        log('Error decoding message: $e');
      }
    }, onDone: () {
      log('Peer disconnected');
      disconnect();
    }, onError: (err) {
      log('Channel error: $err');
      disconnect();
    });
  }

  void sendMessage(String text) {
    if (isConnected) {
      _channel?.sink.add(jsonEncode({'type': 'message', 'text': text}));
      _messageStreamController.add(Message(text: text, isSentByMe: true));
    }
  }

  Future<void> disconnect() async {
    await _channel?.sink.close();
    await _serverSubscription?.cancel();
    await _server?.close(force: true);
    _channel = null;
    _server = null;
    _serverSubscription = null;
    if (connectionNotifier.value != null) {
      connectionNotifier.value = null;
    }
  }

  Future<String> _getIpAddress() async {
    // A more robust way to get the local IP address.
    for (var interface in await NetworkInterface.list()) {
      // Look for a non-loopback, IPv4 address on a Wi-Fi or wired connection.
      for (var addr in interface.addresses) {
        if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
          return addr.address;
        }
      }
    }
    // Fallback if no suitable address is found.
    return '0.0.0.0';
  }
}

// --- UI Widgets ---

// Main Connection Hub Screen
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({Key? key}) : super(key: key);

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final ConnectionService _connectionService = ConnectionService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect to Device'),
      ),
      body: ValueListenableBuilder<ConnectionDetails?>(
        valueListenable: _connectionService.connectionNotifier,
        builder: (context, connectionDetails, child) {
          if (connectionDetails != null) {
            return _buildConnectedView(connectionDetails.peerDeviceName);
          } else {
            return _buildDisconnectedView();
          }
        },
      ),
    );
  }

  Widget _buildConnectedView(String deviceName) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 80),
          const SizedBox(height: 20),
          Text(
            'Connected to:',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            deviceName,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 40),
          ElevatedButton(
            onPressed: () => _connectionService.disconnect(),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
  }

  Widget _buildDisconnectedView() {
    return Center(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildIconButton(
            context: context,
            icon: Icons.qr_code,
            label: 'My QR Code',
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (context) => const MyQrCodeScreen(),
              ));
            },
          ),
          _buildIconButton(
            context: context,
            icon: Icons.qr_code_scanner,
            label: 'Scan QR Code',
            onPressed: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (context) => const ScannerScreen(),
              ));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildIconButton(
      {required BuildContext context,
      required IconData icon,
      required String label,
      required VoidCallback onPressed}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(icon),
          iconSize: 80.0,
          onPressed: onPressed,
          color: Theme.of(context).primaryColor,
        ),
        Text(label),
      ],
    );
  }
}

// Screen for displaying the user's QR code (Server Role)
class MyQrCodeScreen extends StatefulWidget {
  const MyQrCodeScreen({Key? key}) : super(key: key);

  @override
  State<MyQrCodeScreen> createState() => _MyQrCodeScreenState();
}

class _MyQrCodeScreenState extends State<MyQrCodeScreen> {
  String? _serverUrl;

  @override
  void initState() {
    super.initState();
    ConnectionService().startServer().then((url) {
      if (mounted) {
        setState(() {
          _serverUrl = url;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My QR Code'),
      ),
      body: Center(
        child: _serverUrl == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  QrImageView(
                    data: _serverUrl!,
                    version: QrVersions.auto,
                    size: 250.0,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Have the other device scan this code to connect.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
      ),
    );
  }

  @override
  void dispose() {
    // Disconnect if the back button is pressed before a client connects
    if (!ConnectionService().isConnected) {
      ConnectionService().disconnect();
    }
    super.dispose();
  }
}

// Screen for scanning QR codes (Client Role)
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({Key? key}) : super(key: key);

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final MobileScannerController controller = MobileScannerController();
  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    _requestCameraPermission();
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (status.isDenied && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _handleBarcode(BarcodeCapture capture) {
    if (_isConnecting) return;

    final String? qrData = capture.barcodes.firstOrNull?.rawValue;
    if (qrData != null && qrData.startsWith('ws://')) {
      setState(() {
        _isConnecting = true;
      });
      log('Barcode found! $qrData');
      _connectToDevice(qrData);
    }
  }

  Future<void> _connectToDevice(String qrData) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Connecting...')),
    );

    try {
      await ConnectionService().connect(qrData);
      if (mounted) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Handshake complete! Connected.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() {
          _isConnecting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR Code'),
      ),
      body: MobileScanner(
        controller: controller,
        onDetect: _handleBarcode,
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
