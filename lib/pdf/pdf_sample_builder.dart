import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'fonts.dart';
import 'sample_widgets.dart';

/// Huella en escala de grises de una página (16×22, valores 0-255), promediando
/// bloques del raster; compone sobre blanco si hay transparencia.
const kFpW = 16, kFpH = 22;

Uint8List fingerprintOf(PdfRaster r) {
  final w = r.width, h = r.height, px = r.pixels;
  final out = Uint8List(kFpW * kFpH);
  for (var fy = 0; fy < kFpH; fy++) {
    final y0 = (fy * h) ~/ kFpH, y1 = (((fy + 1) * h) ~/ kFpH).clamp(y0 + 1, h);
    for (var fx = 0; fx < kFpW; fx++) {
      final x0 = (fx * w) ~/ kFpW, x1 = (((fx + 1) * w) ~/ kFpW).clamp(x0 + 1, w);
      var sum = 0.0;
      var n = 0;
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          final i = (y * w + x) * 4;
          final a = px[i + 3] / 255.0;
          final lum = 0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2];
          sum += lum * a + 255 * (1 - a);
          n++;
        }
      }
      out[fy * kFpW + fx] = n == 0 ? 255 : (sum / n).round();
    }
  }
  return out;
}

double fingerprintDiff(Uint8List a, Uint8List b) {
  var s = 0;
  for (var i = 0; i < a.length; i++) {
    s += (a[i] - b[i]).abs();
  }
  return s / a.length;
}

/// Elige páginas representativas: la 1.ª y luego cada página cuya huella
/// difiere (> [threshold]) de TODAS las ya elegidas. Máximo [cap].
/// [onProgress] recibe (páginas leídas, total). Devuelve índices 0-based.
Future<List<int>> autoSelectPages(
  Uint8List pdf,
  int pageCount, {
  double threshold = 2.5, // afinado con una agenda real de 398 págs (≈14 elegidas)
  int cap = 30,
  void Function(int done, int total)? onProgress,
  bool Function()? cancelled,
}) async {
  final picked = <int>[];
  final prints = <Uint8List>[];
  const batch = 20;
  for (var start = 0; start < pageCount; start += batch) {
    if (cancelled?.call() ?? false) break;
    final idx = [for (var i = start; i < start + batch && i < pageCount; i++) i];
    var k = 0;
    await for (final r in Printing.raster(pdf, pages: idx, dpi: 14)) {
      final page = idx[k++];
      final fp = fingerprintOf(r);
      if (picked.isEmpty) {
        picked.add(page);
        prints.add(fp);
      } else if (picked.length < cap) {
        var minD = double.infinity;
        for (final p in prints) {
          final d = fingerprintDiff(fp, p);
          if (d < minD) minD = d;
        }
        if (minD > threshold) {
          picked.add(page);
          prints.add(fp);
        }
      }
    }
    onProgress?.call((start + idx.length).clamp(0, pageCount), pageCount);
  }
  return picked;
}

/// Muestra para la clienta a partir de cualquier PDF: cada página elegida
/// (raster ~110 dpi, de a una) con marca de agua y etiqueta "Pág. X de N", más
/// una hoja de resumen. [pages] son índices 0-based.
Future<Uint8List> buildSampleFromPdf({
  required Uint8List source,
  required List<int> pages,
  required int totalPages,
  required String clientName,
  required PdfFonts fonts,
  void Function(int done, int total)? onProgress,
}) async {
  const dpi = 110.0;
  const mm = PdfPageFormat.mm;
  final sorted = [...pages]..sort();
  final name = clientName.trim();
  final doc = pw.Document(title: 'Muestra ${name.isEmpty ? 'agenda' : name}');
  PdfPageFormat? firstFmt;

  for (var k = 0; k < sorted.length; k++) {
    final pageIdx = sorted[k];
    PdfRaster? r;
    await for (final x in Printing.raster(source, pages: [pageIdx], dpi: dpi)) {
      r = x;
    }
    if (r == null) continue;
    final fmt = PdfPageFormat(r.width / dpi * 72, r.height / dpi * 72, marginAll: 0);
    firstFmt ??= fmt;
    final img = pw.MemoryImage(await r.toPng());
    doc.addPage(pw.Page(
      pageFormat: fmt,
      margin: pw.EdgeInsets.zero,
      build: (ctx) => pw.SizedBox(
        width: fmt.width,
        height: fmt.height,
        child: pw.Stack(children: [
          pw.Positioned(left: 0, top: 0, right: 0, bottom: 0, child: pw.Image(img, fit: pw.BoxFit.fill)),
          pw.Positioned(left: 0, top: 0, right: 0, bottom: 0, child: samplePill(fonts, 'Pág. ${pageIdx + 1} de $totalPages')),
          sampleWatermark(fonts, fmt.width),
        ]),
      ),
    ));
    onProgress?.call(k + 1, sorted.length);
  }

  final fmt = firstFmt ?? PdfPageFormat.a5;
  final sc = (fmt.width / mm / 148.0).clamp(0.6, 1.0).toDouble();
  var total = totalPages;
  if (total.isOdd) total++;
  const ink = PdfColors.grey800;
  pw.Widget kv(String k, String v) => pw.Padding(
        padding: pw.EdgeInsets.only(bottom: 1.4 * mm),
        child: pw.RichText(
          text: pw.TextSpan(children: [
            pw.TextSpan(text: '$k: ', style: pw.TextStyle(font: fonts.bold, fontSize: 8.5 * sc, color: kSampleInk)),
            pw.TextSpan(text: v, style: pw.TextStyle(font: fonts.regular, fontSize: 8.5 * sc, color: ink)),
          ]),
        ),
      );
  final list = sorted.map((i) => '${i + 1}').join(', ');
  doc.addPage(pw.Page(
    pageFormat: fmt,
    margin: pw.EdgeInsets.fromLTRB(14 * mm * sc, 14 * mm * sc, 12 * mm * sc, 12 * mm * sc),
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Resumen de tu agenda',
          style: pw.TextStyle(font: fonts.title, fontSize: 14 * sc * fonts.scriptScale, color: kSampleInk)),
      pw.SizedBox(height: 3 * mm),
      if (name.isNotEmpty) kv('Nombre', name),
      kv('Total de páginas', '$totalPages'),
      kv('Hojas físicas', '${total ~/ 2} (a doble cara)'),
      kv('Páginas en esta muestra', '${sorted.length}'),
      pw.Text('Páginas incluidas',
          style: pw.TextStyle(font: fonts.bold, fontSize: 8.5 * sc, color: kSampleInk)),
      pw.SizedBox(height: 1 * mm),
      pw.Text(list, style: pw.TextStyle(font: fonts.regular, fontSize: 7.5 * sc, color: ink)),
      pw.SizedBox(height: 3 * mm),
      sampleCommentsBox(fonts, frame: kSampleFrame, rule: kSampleRule, titleFg: kSampleInk, sc: sc),
      pw.SizedBox(height: 2 * mm),
      sampleFooter(fonts, sc),
    ]),
  ));
  return doc.save();
}
