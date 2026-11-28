import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/supported_formats.dart';
import '../../core/models/document_item.dart';
import '../../core/platform/native_bridge.dart';
import '../../core/providers/documents_provider.dart';
import '../../core/services/local_database_service.dart';
import '../../core/services/offline_pdf_service.dart';
import '../tools/pdf_preview_save_screen.dart';
import '../tools/widgets/cloud_fallback_dialog.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  final DocumentItem document;
  const ReaderScreen({super.key, required this.document});

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  late DocumentItem _doc;
  final PdfViewerController _pdfController = PdfViewerController();
  final ScrollController _scrollController = ScrollController();

  bool _isLandscape = false;
  bool _isSearching = false;
  String _searchQuery = '';
  int _currentPage = 1;
  int _savedPage = 1;
  double _savedOffset = 0.0;

  String? _offlineTextContent;
  List<Uint8List>? _cbzImages;
  bool _loadingContent = true;

  @override
  void initState() {
    super.initState();
    _doc = widget.document;
    _initReader();
  }

  Future<void> _initReader() async {
    final progress = await LocalDatabaseService.getProgress(_doc.path);
    _savedPage = progress.page;
    _savedOffset = progress.offset;
    _currentPage = _savedPage;

    final ext = _doc.extension.toLowerCase();
    if (ext != 'pdf' && !_isImage(ext)) {
      await _loadOfflineFallbackContent(ext);
    }

    if (mounted) {
      setState(() => _loadingContent = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients && _savedOffset > 0) {
          _scrollController.jumpTo(
            _savedOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
          );
        }
      });
    }
  }

  bool _isImage(String ext) =>
      ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'].contains(ext);

  Future<void> _loadOfflineFallbackContent(String ext) async {
    try {
      final file = File(_doc.path);
      if (['txt', 'md', 'rtf', 'fb2'].contains(ext)) {
        _offlineTextContent = await file.readAsString();
      } else if (ext == 'cbz') {
        final bytes = await file.readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        final imgs = <Uint8List>[];
        for (final entry in archive.files) {
          if (entry.isFile &&
              ['jpg', 'jpeg', 'png', 'webp']
                  .any((e) => entry.name.toLowerCase().endsWith(e))) {
            imgs.add(Uint8List.fromList(entry.content as List<int>));
          }
        }
        _cbzImages = imgs;
      } else if (['docx', 'odt', 'epub'].contains(ext)) {
        final bytes = await file.readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        final sb = StringBuffer();
        for (final entry in archive.files) {
          if (entry.isFile &&
              (entry.name.endsWith('.xml') ||
                  entry.name.endsWith('.html') ||
                  entry.name.endsWith('.xhtml'))) {
            final raw = utf8.decode(entry.content as List<int>, allowMalformed: true);
            final stripped = raw.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ');
            if (stripped.trim().isNotEmpty) sb.writeln(stripped.trim());
          }
        }
        _offlineTextContent = sb.toString().trim().isEmpty
            ? 'Basic offline preview unavailable. Use Cloud Server for full formatting.'
            : sb.toString();
      } else {
        _offlineTextContent =
            'Complex format (.${ext.toUpperCase()}) detected. Use Cloud Server for full layout rendering.';
      }
    } catch (_) {
      _offlineTextContent =
          'Unable to parse file offline. Use Cloud Server when online.';
    }
  }

  @override
  void dispose() {
    if (_doc.extension == 'pdf') {
      LocalDatabaseService.saveProgress(_doc.path, _currentPage, 0.0);
    } else if (_scrollController.hasClients) {
      LocalDatabaseService.saveProgress(
          _doc.path, 1, _scrollController.offset);
    }
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _toggleOrientation() async {
    _isLandscape = !_isLandscape;
    await SystemChrome.setPreferredOrientations(
      _isLandscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp],
    );
    setState(() {});
  }

  Future<void> _showOutlineSheet() async {
    if (_doc.extension != 'pdf') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmarks/Outline is available for PDF files.')),
      );
      return;
    }
    final doc = _pdfController.document;
    if (doc == null) return;
    final outline = await doc.loadOutline();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => outline.isEmpty
          ? const SizedBox(
              height: 180,
              child: Center(child: Text('No bookmarks/outline found in this PDF.')),
            )
          : ListView.builder(
              itemCount: outline.length,
              itemBuilder: (_, i) {
                final node = outline[i];
                return ListTile(
                  leading: const Icon(Icons.bookmark_border),
                  title: Text(node.title),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (node.dest != null) {
                      _pdfController.goToDest(node.dest);
                    }
                  },
                );
              },
            ),
    );
  }

  Future<void> _goToPageDialog() async {
    if (_doc.extension != 'pdf') return;
    final ctrl = TextEditingController(text: '$_currentPage');
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Page number'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (page != null && page >= 1) {
      await _pdfController.goToPage(pageNumber: page);
    }
  }

  Future<void> _handleMenuAction(String action) async {
    switch (action) {
      case 'print':
        if (_doc.extension == 'pdf') {
          final bytes = await File(_doc.path).readAsBytes();
          await Printing.layoutPdf(onLayout: (_) => bytes);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Direct printing is supported for PDF files.')),
          );
        }
        break;
      case 'rename':
        final ctrl = TextEditingController(text: _doc.name);
        final newName = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Rename'),
            content: TextField(controller: ctrl),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('Rename')),
            ],
          ),
        );
        if (newName != null && newName.isNotEmpty) {
          final ok = await ref
              .read(documentsProvider.notifier)
              .renameDocument(_doc.path, newName);
          if (ok && mounted) {
            setState(() => _doc = _doc.copyWith(name: newName));
          }
        }
        break;
      case 'manage_pages':
      case 'split':
        if (_doc.extension != 'pdf') return;
        final ctrl = TextEditingController(text: '1,2');
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(action == 'split' ? 'Split PDF' : 'Manage Pages'),
            content: TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'Pages (e.g. 1,2)'),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Preview')),
            ],
          ),
        );
        if (ok == true) {
          final pages = ctrl.text
              .split(',')
              .map((s) => int.tryParse(s.trim()))
              .whereType<int>()
              .where((p) => p >= 1)
              .map((p) => p - 1)
              .toList();
          if (pages.isNotEmpty) {
            final bytes = await OfflinePdfService.extractOrReorderPages(
              pdfPath: _doc.path,
              zeroBasedPages: pages,
            );
            if (mounted) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PdfPreviewSaveScreen(
                    pdfBytes: bytes,
                    baseName: _doc.name,
                    suffix: action,
                    title: action == 'split' ? 'Split PDF' : 'Manage Pages',
                  ),
                ),
              );
            }
          }
        }
        break;
      case 'share':
        await Share.shareXFiles([XFile(_doc.path)]);
        break;
      case 'pdf_to_image':
        if (_doc.extension != 'pdf') return;
        final paths = await OfflinePdfService.pdfToImages(_doc.path);
        await ref.read(documentsProvider.notifier).scanNow();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved ${paths.length} PNG image(s).')),
          );
        }
        break;
      case 'compress':
        if (_doc.extension != 'pdf') return;
        final bytes = await OfflinePdfService.compressPdf(_doc.path);
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PdfPreviewSaveScreen(
                pdfBytes: bytes,
                baseName: _doc.name,
                suffix: 'compressed',
                title: 'Compress PDF',
              ),
            ),
          );
        }
        break;
      case 'merge':
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Use Tools → Merge PDF to combine multiple PDFs.')),
        );
        break;
      case 'goto':
        await _goToPageDialog();
        break;
      case 'shortcut':
        final ok = await NativeBridge.pinShortcut(_doc.path, _doc.name);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ok
                  ? 'Added to home screen'
                  : 'Shortcut request sent to launcher'),
            ),
          );
        }
        break;
      case 'info':
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('File Info'),
            content: Text(
              'Name: ${_doc.name}\n\nSize: ${_doc.formattedSize}\n\nLast Modified: ${DateFormat('dd MMM yyyy, hh:mm a').format(_doc.lastModified)}\n\nPath: ${_doc.path}',
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('Close'))
            ],
          ),
        );
        break;
      case 'favorite':
        final fav =
            await ref.read(documentsProvider.notifier).toggleFavorite(_doc.path);
        if (mounted) {
          setState(() => _doc = _doc.copyWith(isFavorite: fav));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(fav ? 'Added to Favorites' : 'Removed from Favorites'),
            ),
          );
        }
        break;
      case 'delete':
        final ok =
            await ref.read(documentsProvider.notifier).moveToRecycleBin(_doc);
        if (ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Moved to Recycle Bin')),
          );
          Navigator.pop(context);
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = _doc.extension.toLowerCase();
    final isComplex = SupportedFormats.isComplexOfflineFormat(ext);

    return Theme(
      // Default Reading Mode: Light Mode
      data: ThemeData.light(useMaterial3: true),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 0.5,
          title: _isSearching
              ? TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search in document...',
                    border: InputBorder.none,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                )
              : Text(_doc.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              icon: Icon(_isSearching ? Icons.close : Icons.search),
              onPressed: () => setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) _searchQuery = '';
              }),
            ),
            IconButton(
              icon: const Icon(Icons.screen_rotation_outlined),
              onPressed: _toggleOrientation,
            ),
            IconButton(
              icon: const Icon(Icons.bookmarks_outlined),
              onPressed: _showOutlineSheet,
            ),
            IconButton(
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _handleMenuAction('share'),
            ),
            PopupMenuButton<String>(
              onSelected: _handleMenuAction,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'print', child: Text('Print')),
                const PopupMenuItem(value: 'rename', child: Text('Rename')),
                const PopupMenuItem(
                    value: 'manage_pages', child: Text('Manage pages')),
                const PopupMenuItem(value: 'share', child: Text('Share')),
                const PopupMenuItem(
                    value: 'pdf_to_image', child: Text('PDF to Image')),
                const PopupMenuItem(
                    value: 'compress', child: Text('Compress PDF')),
                const PopupMenuItem(value: 'merge', child: Text('Merge PDF')),
                const PopupMenuItem(value: 'split', child: Text('Split PDF')),
                const PopupMenuItem(value: 'goto', child: Text('Go to page')),
                const PopupMenuItem(
                    value: 'shortcut', child: Text('Add to home screen')),
                const PopupMenuItem(value: 'info', child: Text('Info')),
                PopupMenuItem(
                  value: 'favorite',
                  child: Text(_doc.isFavorite
                      ? 'Remove Favorite ★'
                      : 'Add Favorite ☆'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
          ],
        ),
        body: _loadingContent
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (isComplex)
                    MaterialBanner(
                      backgroundColor: Colors.blue.shade50,
                      content: const Text(
                        'Showing basic offline preview. For full layout, process via Cloud Server.',
                        style: TextStyle(fontSize: 12),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => CloudFallbackDialog.show(
                            context: context,
                            ref: ref,
                            featureTitle: 'Cloud Viewer Conversion',
                            inputPath: _doc.path,
                            operationKey: 'convert_to_pdf',
                          ),
                          child: const Text('Cloud Server'),
                        ),
                      ],
                    ),
                  Expanded(child: _buildReaderBody(ext)),
                ],
              ),
      ),
    );
  }

  Widget _buildReaderBody(String ext) {
    if (ext == 'pdf') {
      return PdfViewer.file(
        _doc.path,
        controller: _pdfController,
        params: PdfViewerParams(
          onViewerReady: (document, controller) {
            if (_savedPage > 1 && _savedPage <= document.pages.length) {
              controller.goToPage(pageNumber: _savedPage);
            }
          },
          onPageChanged: (pageNumber) {
            if (pageNumber != null) {
              _currentPage = pageNumber;
              LocalDatabaseService.saveProgress(_doc.path, pageNumber, 0.0);
            }
          },
        ),
      );
    }

    if (_isImage(ext)) {
      return InteractiveViewer(
        child: Center(child: Image.file(File(_doc.path))),
      );
    }

    if (ext == 'cbz' && _cbzImages != null && _cbzImages!.isNotEmpty) {
      return ListView.builder(
        controller: _scrollController,
        itemCount: _cbzImages!.length,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.only(

bottom: 8),
          child: Image.memory(_cbzImages![i]),
        ),
      );
    }

    if (ext == 'md') {
      return Markdown(
        controller: _scrollController,
        data: _offlineTextContent ?? '',
      );
    }

    final text = _offlineTextContent ?? '';
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      child: SelectableText(
        _searchQuery.isEmpty
            ? text
            : text
                .split('\n')
                .where((l) => l.toLowerCase().contains(_searchQuery.toLowerCase()))
                .join('\n'),
        style: const TextStyle(fontSize: 15, height: 1.55, color: Colors.black87),
      ),
    );
  }
}
