import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class OfflinePdfService {
  static Future<Directory> getOutputDirectory() async {
    final extDir = Directory('/storage/emulated/0/Documents/InfiniteDocumentsReader');
    try {
      if (!await extDir.exists()) {
        await extDir.create(recursive: true);
      }
      return extDir;
    } catch (_) {
      final appDir = await getApplicationDocumentsDirectory();
      final fallback = Directory(p.join(appDir.path, 'InfiniteDocumentsReader'));
      if (!await fallback.exists()) await fallback.create(recursive: true);
      return fallback;
    }
  }

  static Future<String> savePdfBytesAsCopy({
    required Uint8List bytes,
    required String baseName,
    required String suffix,
  }) async {
    final dir = await getOutputDirectory();
    final cleanBase = p.basenameWithoutExtension(baseName);
    final outPath = p.join(
      dir.path,
      '${cleanBase}_${suffix}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    final file = File(outPath);
    await file.writeAsBytes(bytes, flush: true);
    return outPath;
  }

  static Future<Uint8List> createPdfFromText({
    required String title,
    required String bodyText,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          if (title.trim().isNotEmpty) ...[
            pw.Text(
              title.trim(),
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 16),
          ],
          pw.Text(bodyText, style: const pw.TextStyle(fontSize: 12, lineSpacing: 4)),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> imagesToPdf(List<String> imagePaths) async {
    final doc = pw.Document();
    for (final path in imagePaths) {
      final bytes = await File(path).readAsBytes();
      final image = pw.MemoryImage(bytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(12),
          build: (context) => pw.Center(
            child: pw.Image(image, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    return doc.save();
  }

  static Future<List<String>> pdfToImages(String pdfPath) async {
    final bytes = await File(pdfPath).readAsBytes();
    final dir = await getOutputDirectory();
    final base = p.basenameWithoutExtension(pdfPath);
    final List<String> savedPaths = [];
    int pageNum = 1;

    await for (final page in Printing.raster(bytes, dpi: 150)) {
      final pngBytes = await page.toPng();
      final outPath = p.join(
        dir.path,
        '${base}_page_${pageNum}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await File(outPath).writeAsBytes(pngBytes, flush: true);
      savedPaths.add(outPath);
      pageNum++;
    }
    return savedPaths;
  }

  static Future<Uint8List> mergePdfs(List<String> pdfPaths) async {
    final doc = pw.Document();
    for (final path in pdfPaths) {
      final bytes = await File(path).readAsBytes();
      await for (final page in Printing.raster(bytes, dpi: 130)) {
        final png = await page.toPng();
        final image = pw.MemoryImage(png);
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(
              page.width.toDouble(),
              page.height.toDouble(),
            ),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(image, fit: pw.BoxFit.fill),
          ),
        );
      }
    }
    return doc.save();
  }

  static Future<Uint8List> extractOrReorderPages({
    required String pdfPath,
    required List<int> zeroBasedPages,
  }) async {
    final bytes = await File(pdfPath).readAsBytes();
    final doc = pw.Document();
    final Map<int, Uint8List> pageImages = {};

    int idx = 0;
    await for (final page in Printing.raster(bytes, dpi: 130)) {
      if (zeroBasedPages.contains(idx)) {
        pageImages[idx] = await page.toPng();
      }
      idx++;
    }

    for (final pIdx in zeroBasedPages) {
      final png = pageImages[pIdx];
      if (png == null) continue;
      final image = pw.MemoryImage(png);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
      );
    }
    return doc.save();
  }

  static Future<Uint8List> compressPdf(String pdfPath, {int quality = 60}) async {
    final bytes = await File(pdfPath).readAsBytes();
    final doc = pw.Document();

    await for (final page in Printing.raster(bytes, dpi: 96)) {
      final pngBytes = await page.toPng();
      final decoded = img.decodePng(pngBytes);
      final compressedBytes = decoded != null
          ? Uint8List.fromList(img.encodeJpg(decoded, quality: quality))
          : pngBytes;
      final image = pw.MemoryImage(compressedBytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
      );
    }
    return doc.save();
  }

  static Future<Uint8List> applyTextAndSignatureToPdf({
    required String pdfPath,
    required int targetPageOneBased,
    String? addedText,
    Uint8List? signaturePngBytes,
    double normalizedX = 0.15,
    double normalizedY = 0.75,
  }) async {
    final bytes = await File(pdfPath).readAsBytes();
    final doc = pw.Document();
    int currentPage = 1;

    await for (final page in Printing.raster(bytes, dpi: 140)) {
      final pngBytes = await page.toPng();
      final bgImage = pw.MemoryImage(pngBytes);
      final pageW = page.width.toDouble();
      final pageH = page.height.toDouble();

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(pageW, pageH),
          margin: pw.EdgeInsets.zero,
          build: (_) {
            final children = <pw.Widget>[
              pw.Positioned.fill(child: pw.Image(bgImage, fit: pw.BoxFit.fill)),
            ];
            if (currentPage == targetPageOneBased) {
              if (addedText != null && addedText.trim().isNotEmpty) {
                children.add(
                  pw.Positioned(
                    left: pageW * normalizedX,
                    top: pageH * normalizedY,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.yellow100,
                        border: pw.Border.all(color: PdfColors.blue700, width: 1),
                      ),
                      child: pw.Text(
                        addedText.trim(),
                        style: pw.TextStyle(
                          fontSize: 18,
                          color: PdfColors.black,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              }
              if (signaturePngBytes != null) {
                final sigImage = pw.MemoryImage(signaturePngBytes);
                children.add(
                  pw.Positioned(
                    left: pageW * normalizedX,
                    top: pageH * (normalizedY + 0.06).clamp(0.0, 0.85),
                    child: pw.Image(sigImage, width: pageW * 0.28),
                  ),
                );
              }
            }
            return pw.Stack(children: children);
          },
        ),
      );
      currentPage++;
    }
    return doc.save();
  }
}
