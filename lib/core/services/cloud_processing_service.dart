import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CloudProcessingResult {
  final bool success;
  final String? outputFilePath;
  final String message;

  const CloudProcessingResult({
    required this.success,
    this.outputFilePath,
    required this.message,
  });
}

class CloudProcessingService {
  static Future<CloudProcessingResult> convertOnCloud({
    required String serverUrl,
    required String inputPath,
    required String targetOperation,
  }) async {
    final cleanUrl = serverUrl.trim();
    if (cleanUrl.isEmpty) {
      return const CloudProcessingResult(
        success: false,
        message: 'Cloud Server URL is not configured in Settings.',
      );
    }

    try {
      final uri = Uri.parse(
        cleanUrl.endsWith('/') ? '${cleanUrl}convert' : '$cleanUrl/convert',
      );
      final request = http.MultipartRequest('POST', uri)
        ..fields['operation'] = targetOperation
        ..files.add(await http.MultipartFile.fromPath('file', inputPath));

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final dir = await getApplicationDocumentsDirectory();
        final outDir = Directory(p.join(dir.path, 'InfiniteDocumentsReader'));
        if (!await outDir.exists()) await outDir.create(recursive: true);

        final ext = targetOperation.contains('word') ? 'docx' : 'pdf';
        final outName =
            '${p.basenameWithoutExtension(inputPath)}_cloud_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final outFile = File(p.join(outDir.path, outName));
        await outFile.writeAsBytes(response.bodyBytes);

        return CloudProcessingResult(
          success: true,
          outputFilePath: outFile.path,
          message: 'Cloud processing completed.',
        );
      }

      return CloudProcessingResult(
        success: false,
        message: 'Server returned HTTP ${response.statusCode}.',
      );
    } catch (e) {
      return const CloudProcessingResult(
        success: false,
        message: 'Unable to reach Cloud Server. Check internet & URL.',
      );
    }
  }
}
