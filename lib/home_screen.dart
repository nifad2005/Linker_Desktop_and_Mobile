import 'package:flutter/material.dart';
import 'package:linker/connection_screen.dart';
import 'package:linker/messaging_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ConnectionService _connectionService = ConnectionService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Linker Home'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ValueListenableBuilder<ConnectionDetails?>(
          valueListenable: _connectionService.connectionNotifier,
          builder: (context, connectionDetails, child) {
            final bool isConnected = connectionDetails != null;
            return GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              children: [
                _buildFeatureCard(
                  context: context,
                  title: 'Instant Messaging',
                  icon: Icons.message,
                  color: Colors.blue,
                  isEnabled: isConnected,
                  onTap: () {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (context) => const MessagingScreen(),
                    ));
                  },
                ),
                _buildFeatureCard(
                  context: context,
                  title: 'Super Fast File Sharing',
                  icon: Icons.folder_zip,
                  color: Colors.orange,
                  isEnabled: false, // Disabled for now
                  onTap: () {
                    // TODO: Implement File Sharing
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFeatureCard({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color color,
    required bool isEnabled,
    required VoidCallback onTap,
  }) {
    return Opacity(
      opacity: isEnabled ? 1.0 : 0.5,
      child: Card(
        elevation: 8.0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
        clipBehavior: Clip.antiAlias, // Ensures the ink splash stays within the rounded corners
        child: InkWell(
          onTap: isEnabled ? onTap : () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('You must be connected to use this feature.'),
            ));
          },
          child: Container(
             decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.withOpacity(0.7), color],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 60, color: Colors.white),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
