import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import '../../../core/providers/documents_provider.dart';
import '../../../core/services/offline_pdf_service.dart';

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

  Future<void> _saveCopy() async {
    setState(() => _isSaving = true);
    try {
      final savedPath = await OfflinePdfService.savePdfBytesAsCopy(
        bytes: widget.pdfBytes,
        baseName: widget.baseName,
        suffix: widget.suffix,
      );
      await ref.read(documentsProvider.notifier).scanNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved copy: ${savedPath.split('/').last}')),
      );
      Navigator.pop(context, savedPath);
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
      body: Container(
        color: Colors.grey.shade200,
        child: PdfViewer.data(
          widget.pdfBytes,
          sourceName: '${widget.baseName}_${widget.suffix}.pdf',
        ),
      ),
    );
  }
}
