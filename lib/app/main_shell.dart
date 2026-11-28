import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../core/models/document_item.dart';
import '../core/platform/native_bridge.dart';
import '../features/home/home_screen.dart';
import '../features/reader/reader_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/tools/tools_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0; // Always starts fresh on Home
  StreamSubscription<String>? _intentSub;

  final List<Widget> _tabs = const [
    HomeScreen(),
    ToolsScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _checkInitialExternalFile();
    _intentSub = NativeBridge.incomingFilesStream.listen(_openExternalPath);
  }

  Future<void> _checkInitialExternalFile() async {
    final path = await NativeBridge.getInitialOpenFile();
    if (path != null && path.isNotEmpty) {
      _openExternalPath(path);
    }
  }

  void _openExternalPath(String path) {
    final file = File(path);
    if (!file.existsSync() || !mounted) return;
    final name = p.basename(path);
    final ext = p.extension(path).replaceFirst('.', '').toLowerCase();
    final doc = DocumentItem(
      path: path,
      name: name,
      extension: ext,
      size: file.lengthSync(),
      lastModified: file.lastModifiedSync(),
    );
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReaderScreen(document: doc)),
    );
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _tabs,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.build_outlined),
            selectedIcon: Icon(Icons.build),
            label: 'Tools',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
