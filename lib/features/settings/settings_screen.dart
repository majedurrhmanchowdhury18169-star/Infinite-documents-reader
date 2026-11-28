import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/platform/native_bridge.dart';
import '../../core/providers/app_settings_provider.dart';
import '../../core/providers/documents_provider.dart';
import '../reader/reader_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _showCloudUrlDialog(
      BuildContext context, WidgetRef ref, String currentUrl) {
    final ctrl = TextEditingController(text: currentUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cloud Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter your Cloud Server API endpoint for complex conversions (PDF to Word, Word to PDF, PPT to PDF).',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: 'https://api.yourserver.com',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(appSettingsProvider.notifier)
                  .setCloudServerUrl(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showThemeDialog(
      BuildContext context, WidgetRef ref, ThemeMode current) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('App theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<ThemeMode>(
              title: const Text('System default'),
              value: ThemeMode.system,
              groupValue: current,
              onChanged: (v) {
                if (v != null) {
                  ref.read(appSettingsProvider.notifier).setThemeMode(v);
                }
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Dark'),
              value: ThemeMode.dark,
              groupValue: current,
              onChanged: (v) {
                if (v != null) {
                  ref.read(appSettingsProvider.notifier).setThemeMode(v);
                }
                Navigator.pop(ctx);
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Light'),
              value: ThemeMode.light,
              groupValue: current,
              onChanged: (v) {
                if (v != null) {
                  ref.read(appSettingsProvider.notifier).setThemeMode(v);
                }
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openFileManagerSheet(BuildContext context, WidgetRef ref) {
    final docs = ref.read(documentsProvider).allDocuments;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scrollCtrl) => Column(
          children: [
            ListTile(
              title: Text('Device Documents (${docs.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              trailing: IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  ref.read(documentsProvider.notifier).scanNow();
                  Navigator.pop(ctx);
                },
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final d = docs[i];
                  return ListTile(
                    leading: const Icon(Icons.insert_drive_file_outlined),
                    title: Text(d.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(d.path,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReaderScreen(document: d),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final themeLabel = switch (settings.themeMode) {
      ThemeMode.system => 'System default',
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('General',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('File Manager'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openFileManagerSheet(context, ref),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.light_mode_outlined),
                  title: const Text('Keep screen on'),
                  value: settings.keepScreenOn,
                  onChanged: (v) =>
                      ref.read(appSettingsProvider.notifier).setKeepScreenOn(v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Row(
                    children: [
                      const Text('Default reader'),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4C8DFF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'New',
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => NativeBridge.openDefaultReaderSettings(),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Share App'),
                  onTap: () => Share.share(
                    'Check out Infinite Documents Reader — a fast, 100% ad-free document reader and PDF studio!',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Display',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('App theme'),
              subtitle: Text(themeLabel),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showThemeDialog(context, ref, settings.themeMode),
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Cloud Processing (Placeholder)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: const Text('Cloud Server URL'),
              subtitle: Text(
                settings.cloudServerUrl.isEmpty
                    ? 'Status: Not configured (Offline mode active)'
                    : 'Status: Configured (${settings.cloudServerUrl})',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () =>
                  _showCloudUrlDialog(context, ref, settings.cloudServerUrl),
            ),
          ),
        ],
      ),
    );
  }
}
