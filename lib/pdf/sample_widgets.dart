import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'fonts.dart';

// Piezas compartidas de la "muestra para la clienta": marca de agua diagonal,
// etiqueta superior y caja "Cambios o comentarios". Las usan tanto la muestra
// generada desde el proyecto (sample_pages.dart) como la hecha desde un PDF.

const kSampleWatermark = 'MUESTRA';
const kSampleBrand = 'Agustinita Papelería';
const _kRad35 = -0.6109; // -35°

/// Colores por defecto (estilo rosa de la app) para muestras desde un PDF.
const kSampleInk = PdfColor.fromInt(0xFF7B4A9E); // títulos
const kSampleFrame = PdfColor.fromInt(0xFFF4B6D4);
const kSampleRule = PdfColor.fromInt(0xFF8E7CC3);
const kSampleAccent = PdfColor.fromInt(0xFFE98BB6);

/// Etiqueta redondeada centrada arriba de la página.
pw.Widget samplePill(PdfFonts f, String text) {
  const mm = PdfPageFormat.mm;
  return pw.Align(
    alignment: pw.Alignment.topCenter,
    child: pw.Padding(
      padding: pw.EdgeInsets.only(top: 2.2 * mm),
      child: pw.Container(
        padding: pw.EdgeInsets.symmetric(horizontal: 2.5 * mm, vertical: 0.7 * mm),
        decoration: pw.BoxDecoration(
          color: PdfColor(1, 1, 1, 0.9),
          border: pw.Border.all(color: PdfColors.grey400, width: 0.3),
          borderRadius: pw.BorderRadius.circular(3 * mm),
        ),
        child: pw.Text(text, style: pw.TextStyle(font: f.regular, fontSize: 6.5, color: PdfColors.grey700)),
      ),
    ),
  );
}

/// Marca de agua diagonal; [widthPt] = ancho de la página en puntos.
/// Debe ir dentro de un Stack.
pw.Widget sampleWatermark(PdfFonts f, double widthPt) {
  final w = widthPt;
  return pw.Positioned(
    left: 0, top: 0, right: 0, bottom: 0,
    child: pw.Center(
      child: pw.Transform.rotate(
        angle: _kRad35,
        child: pw.Opacity(
          opacity: 0.15,
          child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
            pw.Text(kSampleWatermark,
                style: pw.TextStyle(font: f.bold, fontSize: w * 0.17, color: PdfColors.grey700)),
            pw.Text('· $kSampleBrand ·',
                style: pw.TextStyle(font: f.bold, fontSize: w * 0.065, color: PdfColors.grey700)),
          ]),
        ),
      ),
    ),
  );
}

/// Caja con renglones "Cambios o comentarios" (ocupa el espacio restante: va
/// dentro de una Column).
pw.Widget sampleCommentsBox(PdfFonts f,
    {required PdfColor frame, required PdfColor rule, required PdfColor titleFg, required double sc}) {
  const mm = PdfPageFormat.mm;
  final ruleStep = 7 * mm * sc;
  return pw.Expanded(
    child: pw.Container(
      width: double.infinity,
      padding: pw.EdgeInsets.all(2.5 * mm),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: frame, width: 0.8),
        borderRadius: pw.BorderRadius.circular(2 * mm),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Cambios o comentarios',
            style: pw.TextStyle(font: f.bold, fontSize: 8.5 * sc, color: titleFg)),
        pw.Expanded(
          child: pw.LayoutBuilder(builder: (c, cs) {
            final h = cs?.maxHeight ?? 0;
            final n = ((h - 2 * mm) / ruleStep).floor().clamp(0, 40);
            return pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                for (var i = 0; i < n; i++)
                  pw.Container(
                    height: ruleStep,
                    decoration: pw.BoxDecoration(
                        border: pw.Border(bottom: pw.BorderSide(color: rule, width: 0.4))),
                  ),
              ],
            );
          }),
        ),
      ]),
    ),
  );
}

/// Pie "Agustinita Papelería".
pw.Widget sampleFooter(PdfFonts f, double sc) => pw.Center(
    child: pw.Text(kSampleBrand,
        style: pw.TextStyle(font: f.regular, fontSize: 6.5 * sc, color: PdfColors.grey600)));
