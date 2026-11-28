import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_settings_provider.dart';
import '../../../core/providers/documents_provider.dart';
import '../../../core/services/cloud_processing_service.dart';

class CloudFallbackDialog {
  static Future<String?> show({
    required BuildContext context,
    required WidgetRef ref,
    required String featureTitle,
    required String inputPath,
    required String operationKey,
  }) async {
    final settings = ref.read(appSettingsProvider);
    bool isProcessing = false;
    String? errorMsg;

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final hasUrl = settings.cloudServerUrl.trim().isNotEmpty;

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.cloud_outlined, color: Color(0xFF4C8DFF)),
                const SizedBox(width: 10),
                Expanded(child: Text(featureTitle)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Offline processing is unavailable for this complex conversion. You can process it via your Cloud Server when online.',
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.blueGrey.withOpacity(0.15),
                  ),
                  child: Text(
                    hasUrl
                        ? 'Server: ${settings.cloudServerUrl}'
                        : 'Cloud Server URL: Not configured (Set in Settings → Cloud Processing)',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                  ),
                ],
                if (isProcessing) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: isProcessing ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: isProcessing || !hasUrl
                    ? null
                    : () async {
                        setState(() {
                          isProcessing = true;
                          errorMsg = null;
                        });
                        final res = await CloudProcessingService.convertOnCloud(
                          serverUrl: settings.cloudServerUrl,
                          inputPath: inputPath,
                          targetOperation: operationKey,
                        );
                        if (!ctx.mounted) return;
                        if (res.success && res.outputFilePath != null) {
                          await ref.read(documentsProvider.notifier).scanNow();
                          if (ctx.mounted) {
                            Navigator.pop(ctx, res.outputFilePath);
                          }
                        } else {
                          setState(() {
                            isProcessing = false;
                            errorMsg = res.message;
                          });
                        }
                      },
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Process via Cloud'),
              ),
            ],
          );
        },
      ),
    );
  }
}
