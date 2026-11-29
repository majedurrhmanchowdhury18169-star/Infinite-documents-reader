import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'pdf_preview_save_screen.dart';

enum PdfEditMode { annotate, addText, fillAndSign }

class _Stroke {
  final List<Offset> points;
  final Color color;
  final double width;
  _Stroke(this.points, this.color, this.width);
}

class PdfInteractiveEditorScreen extends StatefulWidget {
  final String pdfPath;
  final String fileName;
  final PdfEditMode mode;

  const PdfInteractiveEditorScreen({
    super.key,
    required this.pdfPath,
    required this.fileName,
    required this.mode,
  });

  @override
  State<PdfInteractiveEditorScreen> createState() =>
      _PdfInteractiveEditorScreenState();
}

class _PdfInteractiveEditorScreenState
    extends State<PdfInteractiveEditorScreen> {
  final List<Uint8List> _pagePngs = [];
  final List<Size> _pageSizes = [];
  bool _loading = true;
  bool _building = false;
  int _pageIndex = 0;

  // Annotate strokes per page
  final Map<int, List<_Stroke>> _strokesPerPage = {};
  Color _penColor = Colors.yellow.withOpacity(0.45);
  double _penWidth = 14.0;

  // Draggable Text per page (normalized 0..1)
  final Map<int, String> _textPerPage = {};
  final Map<int, Offset> _textPosPerPage = {};

  // Draggable Signature per page
  Uint8List? _signaturePng;
  Offset _sigPos = const Offset(0.3, 0.7);
  double _sigScale = 0.30;

  @override
  void initState() {
    super.initState();
    if (widget.mode == PdfEditMode.annotate) {
      _penColor = Colors.yellow.withOpacity(0.45);
      _penWidth = 14.0;
    }
    _loadPages();
  }

  Future<void> _loadPages() async {
    final bytes = await File(widget.pdfPath).readAsBytes();
    await for (final page in Printing.raster(bytes, dpi: 120)) {
      final png = await page.toPng();
      _pagePngs.add(png);
      _pageSizes.add(Size(page.width.toDouble(), page.height.toDouble()));
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _promptAddText() async {
    final ctrl = TextEditingController(text: _textPerPage[_pageIndex] ?? '');
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Text'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Type text to place on page...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Place')),
        ],
      ),
    );
    if (res != null && res.isNotEmpty && mounted) {
      setState(() {
        _textPerPage[_pageIndex] = res;
        _textPosPerPage.putIfAbsent(_pageIndex, () => const Offset(0.2, 0.4));
      });
    }
  }

  Future<void> _promptDrawSignature() async {
    final List<Offset?> pts = [];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Draw Signature'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 150,
                width: 280,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey),
                ),
                child: GestureDetector(
                  onPanUpdate: (d) =>
                      setDlgState(() => pts.add(d.localPosition)),
                  onPanEnd: (_) => setDlgState(() => pts.add(null)),
                  child: CustomPaint(painter: _SigPadPainter(pts)),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setDlgState(() => pts.clear()),
                  child: const Text('Clear'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Use Signature')),
          ],
        ),
      ),
    );

    if (ok == true && pts.isNotEmpty) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..color = Colors.black
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < pts.length - 1; i++) {
        if (pts[i] != null && pts[i + 1] != null) {
          canvas.drawLine(pts[i]!, pts[i + 1]!, paint);
        }
      }
      final picture = recorder.endRecording();
      final img = await picture.toImage(280, 150);
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bd != null && mounted) {
        setState(() => _signaturePng = bd.buffer.asUint8List());
      }
    }
  }

  Future<Uint8List?> _renderAnnotationOverlay(
      int pageIdx, double w, double h) async {
    final strokes = _strokesPerPage[pageIdx];
    if (strokes == null || strokes.isEmpty) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      if (s.points.isNotEmpty) {
        path.moveTo(s.points.first.dx * w, s.points.first.dy * h);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx * w, s.points[i].dy * h);
        }
        canvas.drawPath(path, paint);
      }
    }
    final pic = recorder.endRecording();
    final img = await pic.toImage(w.toInt(), h.toInt());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    return bd?.buffer.asUint8List();
  }

  Future<void> _exportAndPreview() async {
    setState(() => _building = true);
    try {
      final doc = pw.Document();
      for (int i = 0; i < _pagePngs.length; i++) {
        final sz = _pageSizes[i];
        final bg = pw.MemoryImage(_pagePngs[i]);
        final overlayBytes =
            await _renderAnnotationOverlay(i, sz.width, sz.height);
        final text = _textPerPage[i];
        final textPos = _textPosPerPage[i] ?? const Offset(0.2, 0.4);

        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(sz.width, sz.height),
            margin: pw.EdgeInsets.zero,
            build: (_) {
              final children = <pw.Widget>[
                pw.Positioned.fill(child: pw.Image(bg, fit: pw.BoxFit.fill)),
              ];
              if (overlayBytes != null) {
                children.add(
                  pw.Positioned.fill(
                    child: pw.Image(pw.MemoryImage(overlayBytes),
                        fit: pw.BoxFit.fill),
                  ),
                );
              }
              if (text != null && text.isNotEmpty) {
                children.add(
                  pw.Positioned(
                    left: textPos.dx * sz.width,
                    top: textPos.dy * sz.height,
                    child: pw.Text(
                      text,
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900,
                      ),
                    ),
                  ),
                );
              }
              if (_signaturePng != null && i == _pageIndex) {
                children.add(
                  pw.Positioned(
                    left: _sigPos.dx * sz.width,
                    top: _sigPos.dy * sz.height,
                    child: pw.Image(
                      pw.MemoryImage(_signaturePng!),
                      width: sz.width * _sigScale,
                    ),
                  ),
                );
              }
              return pw.Stack(children: children);
            },
          ),
        );
      }

      final outBytes = await doc.save();
      if (!mounted) return;
      setState(() => _building = false);
      final title = switch (widget.mode) {
        PdfEditMode.annotate => 'Annotate PDF',
        PdfEditMode.addText => 'Add Text',
        PdfEditMode.fillAndSign => 'Fill & Sign',
      };
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PdfPreviewSaveScreen(
            pdfBytes: outBytes,
            baseName: widget.fileName,
            suffix: 'edited',
            title: title,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _building = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error preparing preview: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.mode) {
      PdfEditMode.annotate => 'Annotate (Draw on page)',
      PdfEditMode.addText => 'Add Text (Drag to position)',
      PdfEditMode.fillAndSign => 'Fill & Sign (Drag signature)',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontSize: 16)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _loading || _building ? null : _exportAndPreview,
              child: Text(_building ? 'Preparing...' : 'Preview & Save'),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_pagePngs.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: _pageIndex > 0
                              ? () => setState(() => _pageIndex--)
                              : null,
                        ),
                        Text('Page ${_pageIndex + 1} / ${_pagePngs.length}'),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: _pageIndex < _pagePngs.length - 1
                              ? () => setState(() => _pageIndex++)
                              : null,
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _pageSizes[_pageIndex].width /
                          _pageSizes[_pageIndex].height,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final h = constraints.maxHeight;
                          final strokes = _strokesPerPage[_pageIndex] ?? [];
                          final text = _textPerPage[_pageIndex];
                          final textPos =
                              _textPosPerPage[_pageIndex] ?? const Offset(0.2, 0.4);

                          return Stack(
                            children: [
                              Positioned.fill(
                                child: Image.memory(_pagePngs[_pageIndex],
                                    fit: BoxFit.fill),
                              ),
                              if (widget.mode == PdfEditMode.annotate)
                                Positioned.fill(
                                  child: GestureDetector(
                                    onPanStart: (d) {
                                      final norm = Offset(
                                        (d.localPosition.dx / w).clamp(0.0, 1.0),
                                        (d.localPosition.dy / h).clamp(0.0, 1.0),
                                      );
                                      setState(() {
                                        _strokesPerPage
                                            .putIfAbsent(_pageIndex, () => [])
                                            .add(_Stroke(
                                                [norm], _penColor, _penWidth));
                                      });
                                    },
                                    onPanUpdate: (d) {
                                      final norm = Offset(
                                        (d.localPosition.dx / w).clamp(0.0, 1.0),
                                        (d.localPosition.dy / h).clamp(0.0, 1.0),
                                      );
                                      setState(() {
                                        _strokesPerPage[_pageIndex]
                                            ?.last
                                            .points
                                            .add(norm);
                                      });
                                    },
                                    child: CustomPaint(
                                      painter: _PageStrokesPainter(strokes),
                                    ),
                                  ),
                                ),
                              if (text != null && text.isNotEmpty)
                                Positioned(
                                  left: textPos.dx * w,
                                  top: textPos.dy * h,
                                  child: GestureDetector(
                                    onPanUpdate: (d) {
                                      setState(() {
                                        final cur = _textPosPerPage[_pageIndex] ??
                                            const Offset(0.2, 0.4);
                                        _textPosPerPage[_pageIndex] = Offset(
                                          (cur.dx + d.delta.dx / w)
                                              .clamp(0.0, 0.85),
                                          (cur.dy + d.delta.dy / h)
                                              .clamp(0.0, 0.90),
                                        );
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 3),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                            color: Colors.blueAccent, width: 1),
                                        color: Colors.white.withOpacity(0.7),
                                      ),
                                      child: Text(
                                        text,
                                        style: const TextStyle(
                                          color: Colors.indigo,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (_signaturePng != null)
                                Positioned(
                                  left: _sigPos.dx * w,
                                  top: _sigPos.dy * h,
                                  child: GestureDetector(
                                    onPanUpdate: (d) {
                                      setState(() {
                                        _sigPos = Offset(
                                          (_sigPos.dx + d.delta.dx / w)
                                              .clamp(0.0, 0.85),
                                          (_sigPos.dy + d.delta.dy / h)
                                              .clamp(0.0, 0.85),
                                        );
                                      });
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                            color: Colors.blueAccent, width: 1),
                                      ),
                                      child: Image.memory(
                                        _signaturePng!,
                                        width: w * _sigScale,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: _buildBottomBar(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildBottomBar() {
    switch (widget.mode) {
      case PdfEditMode.annotate:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _colorBtn(Colors.yellow.withOpacity(0.45), 14.0, 'Highlight'),
            _colorBtn(Colors.blueAccent, 4.0, 'Blue Pen'),
            _colorBtn(Colors.redAccent, 4.0, 'Red Pen'),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  final list = _strokesPerPage[_pageIndex];
                  if (list != null && list.isNotEmpty) list.removeLast();
                });
              },
              icon: const Icon(Icons.undo),
              label: const Text('Undo'),
            ),
          ],
        );
      case PdfEditMode.addText:
        return FilledButton.icon(
          onPressed: _promptAddText,
          icon: const Icon(Icons.text_fields),
          label: Text(_textPerPage[_pageIndex] == null
              ? 'Tap to Add Text'
              : 'Edit Text'),
        );
      case PdfEditMode.fillAndSign:
        return Row(
          children: [
            FilledButton.icon(
              onPressed: _promptDrawSignature,
              icon: const Icon(Icons.draw),
              label: Text(_signaturePng == null
                  ? 'Draw Signature'
                  : 'Redraw'),
            ),
            if (_signaturePng != null) ...[
              const SizedBox(width: 12),
              const Text('Size:'),
              Expanded(
                child: Slider(
                  value: _sigScale,
                  min: 0.15,
                  max: 0.55,
                  onChanged: (v) => setState(() => _sigScale = v),
                ),
              ),
            ],
          ],
        );
    }
  }

  Widget _colorBtn(Color c, double width, String label) {
    final selected = _penColor == c && _penWidth == width;
    return InkWell(
      onTap: () => setState(() {
        _penColor = c;
        _penWidth = width;
      }),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: c.withOpacity(1.0),
            child: selected ? const Icon(Icons.check, size: 16, color: Colors.black) : null,
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 10)),
        ],
      ),
    );
  }
}

class _PageStrokesPainter extends CustomPainter {
  final List<_Stroke> strokes;
  _PageStrokesPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      if (s.points.isNotEmpty) {
        path.moveTo(s.points.first.dx * size.width, s.points.first.dy * size.height);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx * size.width, s.points[i].dy * size.height);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PageStrokesPainter oldDelegate) => true;
}

class _SigPadPainter extends CustomPainter {
  final List<Offset?> points;
  _SigPadPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(points[i]!, points[i + 1]!, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SigPadPainter oldDelegate) => true;
}
