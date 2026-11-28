import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/models/document_item.dart';
import '../../core/providers/documents_provider.dart';
import '../../core/services/offline_pdf_service.dart';
import 'all_formats_screen.dart';
import 'pdf_preview_save_screen.dart';
import 'recycle_bin_screen.dart';
import 'widgets/cloud_fallback_dialog.dart';

class ToolsScreen extends ConsumerWidget {
  const ToolsScreen({super.key});

  Future<DocumentItem?> _pickDocument(
    BuildContext context,
    WidgetRef ref, {
    required List<String> allowedExts,
    required String title,
  }) async {
    final docs = ref
        .read(documentsProvider)
        .allDocuments
        .where((d) => allowedExts.contains(d.extension.toLowerCase()))
        .toList();

    if (docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No ${allowedExts.join("/").toUpperCase()} files found.')),
      );
      return null;
    }

    return showModalBottomSheet<DocumentItem>(
      context: context,
      builder: (ctx) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: docs.length,
              itemBuilder: (_, i) {
                final doc = docs[i];
                return ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(doc.formattedSize),
                  onTap: () => Navigator.pop(ctx, doc),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPreview(
    BuildContext context, {
    required Uint8List bytes,
    required String baseName,
    required String suffix,
    required String title,
  }) async {
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PdfPreviewSaveScreen(
          pdfBytes: bytes,
          baseName: baseName,
          suffix: suffix,
          title: title,
        ),
      ),
    );
  }

  Future<void> _handleImageToPdf(BuildContext context) async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    if (images.isEmpty) return;
    final bytes = await OfflinePdfService.imagesToPdf(
      images.map((x) => x.path).toList(),
    );
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: 'Images_PDF',
      suffix: 'converted',
      title: 'Image to PDF',
    );
  }

  Future<void> _handleCreatePdf(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create PDF'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Document Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyCtrl,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Content',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Preview'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final bytes = await OfflinePdfService.createPdfFromText(
      title: titleCtrl.text,
      bodyText: bodyCtrl.text,
    );
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: titleCtrl.text.trim().isEmpty ? 'NewDocument' : titleCtrl.text.trim(),
      suffix: 'created',
      title: 'Create PDF',
    );
  }

  Future<void> _handlePdfToImage(BuildContext context, WidgetRef ref) async {
    final doc = await _pickDocument(context, ref,
        allowedExts: ['pdf'], title: 'Select PDF for Image Export');
    if (doc == null) return;
    final paths = await OfflinePdfService.pdfToImages(doc.path);
    await ref.read(documentsProvider.notifier).scanNow();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Exported ${paths.length} PNG image(s) to Documents.')),
    );
  }

  Future<void> _handleMergePdf(BuildContext context, WidgetRef ref) async {
    final pdfs = ref
        .read(documentsProvider)
        .allDocuments
        .where((d) => d.extension == 'pdf')
        .toList();
    if (pdfs.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least 2 PDFs are required to merge.')),
      );
      return;
    }

    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Select PDFs to Merge'),
          content: SizedBox(
            width: double.maxFinite,
            height: 320,
            child: ListView.builder(
              itemCount: pdfs.length,
              itemBuilder: (_, i) {
                final d = pdfs[i];
                final checked = selected.contains(d.path);
                return CheckboxListTile(
                  value: checked,
                  title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      selected.add(d.path);
                    } else {
                      selected.remove(d.path);
                    }
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.length >= 2 ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Preview Merge'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final bytes = await OfflinePdfService.mergePdfs(selected.toList());
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: 'Merged_PDF',
      suffix: 'merged',
      title: 'Merge PDF',
    );
  }

  Future<void> _handleSplitOrManagePages(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String suffix,
  }) async {
    final doc = await _pickDocument(context, ref,
        allowedExts: ['pdf'], title: 'Select PDF ($title)');
    if (doc == null || !context.mounted) return;

    final ctrl = TextEditingController(text: '1,2');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Pages to keep/order (e.g. 1,3,2)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Preview'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final pages = ctrl.text
        .split(',')
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .where((p) => p >= 1)
        .map((p) => p - 1)
        .toList();
    if (pages.isEmpty) return;

    final bytes = await OfflinePdfService.extractOrReorderPages(
      pdfPath: doc.path,
      zeroBasedPages: pages,
    );
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: doc.name,
      suffix: suffix,
      title: title,
    );
  }

  Future<void> _handleCompressPdf(BuildContext context, WidgetRef ref) async {
    final doc = await _pickDocument(context, ref,
        allowedExts: ['pdf'], title: 'Select PDF to Compress');
    if (doc == null) return;
    final bytes = await OfflinePdfService.compressPdf(doc.path);
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: doc.name,
      suffix: 'compressed',
      title: 'Compress PDF',
    );
  }

  Future<void> _handleEditPdf(
    BuildContext context,
    WidgetRef ref, {
    required String modeTitle,
    required bool includeSignature,
  }) async {
    final doc = await _pickDocument(context, ref,
        allowedExts: ['pdf'], title: 'Select PDF ($modeTitle)');
    if (doc == null || !context.mounted) return;

    final pageCtrl = TextEditingController(text: '1');
    final textCtrl = TextEditingController();
    final List<Offset?> points = [];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(modeTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pageCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Target Page Number'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  decoration: InputDecoration(
                    labelText: includeSignature
                        ? 'Signer Name / Note (optional)'
                        : 'Annotation / Text to Add',
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (includeSignature) ...[
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Draw Signature below:', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 130,
                    width: double.maxFinite,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey),
                    ),
                    child: GestureDetector(
                      onPanUpdate: (details) {
                        setState(() => points.add(details.localPosition));
                      },
                      onPanEnd: (_) => setState(() => points.add(null)),
                      child: CustomPaint(
                        painter: _SignaturePainter(points),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() => points.clear()),
                      child: const Text('Clear Signature'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Preview'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    Uint8List? sigBytes;
    if (includeSignature && points.isNotEmpty) {
      sigBytes = await _renderSignaturePng(points);
    }

    final targetPage = int.tryParse(pageCtrl.text.trim()) ?? 1;
    final bytes = await OfflinePdfService.applyTextAndSignatureToPdf(
      pdfPath: doc.path,
      targetPageOneBased: targetPage < 1 ? 1 : targetPage,
      addedText: textCtrl.text,
      signaturePngBytes: sigBytes,
    );
    if (!context.mounted) return;
    await _openPreview(
      context,
      bytes: bytes,
      baseName: doc.name,
      suffix: 'edited',
      title: modeTitle,
    );
  }

  Future<Uint8List?> _renderSignaturePng(List<Offset?> points) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(points[i]!, points[i + 1]!, paint);
      }
    }
    final picture = recorder.endRecording();
    final img = await picture.toImage(300, 130);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tools')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_copy_outlined, color: Color(0xFF4C8DFF)),
              title: const Text('All Format', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('View all 20 supported formats & live counts'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AllFormatsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text('Create & Convert',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          _ToolsGrid(items: [
            _ToolTileData('Image to PDF', Icons.image_outlined,
                () => _handleImageToPdf(context)),
            _ToolTileData('Create PDF', Icons.note_add_outlined,
                () => _handleCreatePdf(context)),
            _ToolTileData('PDF to Word', Icons.description_outlined, () async {
              final doc = await _pickDocument(context, ref,
                  allowedExts: ['pdf'], title: 'Select PDF for Word Conversion');
              if (doc != null && context.mounted) {
                await CloudFallbackDialog.show(
                  context: context,
                  ref: ref,
                  featureTitle: 'PDF to Word',
                  inputPath: doc.path,
                  operationKey: 'pdf_to_word',
                );
              }
            }),
            _ToolTileData('Word to PDF', Icons.article_outlined, () async {
              final doc = await _pickDocument(context, ref,
                  allowedExts: ['doc', 'docx'], title: 'Select Word File');
              if (doc != null && context.mounted) {
                await CloudFallbackDialog.show(
                  context: context,
                  ref: ref,
                  featureTitle: 'Word to PDF',
                  inputPath: doc.path,
                  operationKey: 'word_to_pdf',
                );
              }
            }),
            _ToolTileData('PDF to Image', Icons.collections_outlined,
                () => _handlePdfToImage(context, ref)),
            _ToolTileData('PPT to PDF', Icons.slideshow_outlined, () async {
              final doc = await _pickDocument(context, ref,
                  allowedExts: ['ppt', 'pptx'], title: 'Select PowerPoint File');
              if (doc != null && context.mounted) {
                await CloudFallbackDialog.show(
                  context: context,
                  ref: ref,
                  featureTitle: 'PPT to PDF',
                  inputPath: doc.path,
                  operationKey: 'ppt_to_pdf',
                );
              }
            }),
          ]),
          const SizedBox(height: 20),
          const Text('Edit & Manage',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          _ToolsGrid(items: [
            _ToolTileData(
                'Annotate',
                Icons.edit_note_outlined,
                () => _handleEditPdf(context, ref,
                    modeTitle: 'Annotate PDF', includeSignature: false)),
            _ToolTileData(
                'Add text',
                Icons.text_fields,
                () => _handleEditPdf(context, ref,
                    modeTitle: 'Add Text to PDF', includeSignature: false)),
            _ToolTileData(
                'Fill & Sign',
                Icons.draw_outlined,
                () => _handleEditPdf(context, ref,
                    modeTitle: 'Fill & Sign PDF', includeSignature: true)),
            _ToolTileData('Merge PDF', Icons.merge_type,
                () => _handleMergePdf(context, ref)),
            _ToolTileData(
                'Split PDF',
                Icons.call_split,
                () => _handleSplitOrManagePages(context, ref,
                    title: 'Split PDF', suffix: 'split')),
            _ToolTileData(
                'Manage pages',
                Icons.layers_outlined,
                () => _handleSplitOrManagePages(context, ref,
                    title: 'Manage Pages', suffix: 'reordered')),
            _ToolTileData('Compress PDF', Icons.compress,
                () => _handleCompressPdf(context, ref)),
            _ToolTileData('Recycle bin', Icons.delete_outline, () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RecycleBinScreen()),
              );
            }),
          ]),
        ],
      ),
    );
  }
}

class _ToolTileData {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _ToolTileData(this.label, this.icon, this.onTap);
}

class _ToolsGrid extends StatelessWidget {
  final List<_ToolTileData> items;
  const _ToolsGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.05,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: item.onTap,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 28, color: const Color(0xFF4C8DFF)),
                  const SizedBox(height: 8),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<Offset?> points;
  _SignaturePainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(points[i]!, points[i + 1]!, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
