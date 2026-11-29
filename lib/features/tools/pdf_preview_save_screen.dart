import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import '../../core/providers/documents_provider.dart';
import '../../core/services/offline_pdf_service.dart';

class PdfPreviewSaveScreen extends ConsumerStatefulWidget {
  final Uint8List pdfBytes;
  final String baseName;
  final String suffix;
  final String title;

  const PdfPreviewSaveScreen({
    super.key,
    required this.pdfBytes,
    required this.baseName,
    required this.suffix,
    required this.title,
  });

  @override
  ConsumerState<PdfPreviewSaveScreen> createState() =>
      _PdfPreviewSaveScreenState();
}

class _PdfPreviewSaveScreenState extends ConsumerState<PdfPreviewSaveScreen> {
  bool _isSaving = false;
  late TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    final cleanBase = p.basenameWithoutExtension(widget.baseName);
    _nameCtrl = TextEditingController(text: '${cleanBase}_${widget.suffix}');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCopy() async {
    setState(() => _isSaving = true);
    try {
      final dir = await OfflinePdfService.getOutputDirectory();
      var rawName = _nameCtrl.text.trim();
      if (rawName.isEmpty) {
        rawName = 'Document_${DateTime.now().millisecondsSinceEpoch}';
      }
      if (!rawName.toLowerCase().endsWith('.pdf')) {
        rawName = '$rawName.pdf';
      }
      final outPath = p.join(dir.path, rawName);
      final file = File(outPath);
      await file.writeAsBytes(widget.pdfBytes, flush: true);

      await ref.read(documentsProvider.notifier).scanNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved copy: $rawName')),
      );
      Navigator.pop(context, outPath);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Preview: ${widget.title}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _saveCopy,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_alt),
              label: Text(_isSaving ? 'Saving...' : 'Save Copy'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: Theme.of(context).colorScheme.surface,
            child: TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'File name (edit before saving)',
                suffixText: '.pdf',
                prefixIcon: Icon(Icons.drive_file_rename_outline),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: Container(
              color: Colors.grey.shade200,
              child: PdfViewer.data(
                widget.pdfBytes,
                sourceName: '${widget.baseName}_${widget.suffix}.pdf',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
