part of 'agenda_builder.dart';

// Muestra liviana para la clienta: portada + 1 página de ejemplo por sección
// (con marca de agua) + hoja resumen. Páginas sueltas, sin imposición.

const _kSampleWatermark = 'MUESTRA';
const _kBrand = 'Agustinita Papelería';
const _kRad35 = -0.6109; // -35°

/// Etiquetas de la agenda infantil clásica (lista `pages`).
const _legacyKindLabels = <PageKind, String>{
  PageKind.owner: 'Datos personales',
  PageKind.notes: 'Mis notas',
  PageKind.handwriting: 'Mi caligrafía',
  PageKind.calendar: 'Calendario',
  PageKind.drawWrite: 'Dibujo y escribo',
  PageKind.feelings: 'Cómo me siento hoy',
  PageKind.therapyTasks: 'Mis tareas del psicólogo',
  PageKind.homework: 'Desarrollo de mi tarea',
  PageKind.savings: 'Mis primeros ahorros',
  PageKind.achievements: 'Mis logros',
  PageKind.creative: 'Escritura creativa',
  PageKind.namePage: 'Página del nombre',
  PageKind.custom: 'Página extra',
  PageKind.blank: 'Página en blanco',
};

class _SampleGroup {
  final String label;
  final List<int> indexes = []; // posiciones en la agenda completa
  _SampleGroup(this.label);
  int get count => indexes.length;
}

extension AgendaSampleBuilder on AgendaBuilder {
  /// Grupos por tipo de página, en orden de lectura (primera aparición).
  List<_SampleGroup> _sampleGroups() {
    final groups = <Object, _SampleGroup>{};
    final pp = job.plannerPages;
    if (pp != null) {
      for (var i = 0; i < pp.length; i++) {
        final p = pp[i];
        final key = p.kind == SectionKind.custom ? 'custom:${p.title}' : p.kind;
        final label = p.kind == SectionKind.custom
            ? ((p.title ?? '').isEmpty ? 'Página extra' : p.title!)
            : sectionDef(p.kind).label;
        groups.putIfAbsent(key, () => _SampleGroup(label)).indexes.add(i);
      }
    } else {
      for (var i = 0; i < job.pages.length; i++) {
        final d = job.pages[i];
        if (d.kind == PageKind.blank) continue;
        final key = d.kind == PageKind.custom ? 'custom:${d.title}' : d.kind;
        final label = d.kind == PageKind.custom && (d.title ?? '').isNotEmpty
            ? d.title!
            : (_legacyKindLabels[d.kind] ?? d.kind.name);
        groups.putIfAbsent(key, () => _SampleGroup(label)).indexes.add(i);
      }
    }
    return groups.values.toList();
  }

  /// Páginas de ejemplo de un grupo: la primera; en planificación semanal
  /// (2 págs. por semana) también la segunda página de esa misma semana.
  List<int> _sampleIndexes(_SampleGroup g) {
    final pp = job.plannerPages;
    final first = g.indexes.first;
    if (pp != null) {
      final p = pp[first];
      if (sectionDef(p.kind).placement == Placement.perWeek && p.kind != SectionKind.daily) {
        return [
          for (final i in g.indexes)
            if (pp[i].weekStart == p.weekStart) i
        ].take(2).toList();
      }
    }
    return [first];
  }

  pw.Widget _samplePill(String text) => pw.Align(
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

  pw.Widget _sampleWatermark(double wMm) {
    final w = wMm * mm;
    return pw.Positioned(
      left: 0, top: 0, right: 0, bottom: 0,
      child: pw.Center(
        child: pw.Transform.rotate(
          angle: _kRad35,
          child: pw.Opacity(
            opacity: 0.15,
            child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
              pw.Text(_kSampleWatermark,
                  style: pw.TextStyle(font: f.bold, fontSize: w * 0.17, color: PdfColors.grey700)),
              pw.Text('· $_kBrand ·',
                  style: pw.TextStyle(font: f.bold, fontSize: w * 0.065, color: PdfColors.grey700)),
            ]),
          ),
        ),
      ),
    );
  }

  /// PDF de muestra: portada (si hay arte), una página por sección con marca de
  /// agua y etiqueta, y un resumen final. Lleva el proyecto incrustado.
  Future<Uint8List> buildSample({required String templateLabel}) async {
    final slug = job.name.trim().isEmpty ? 'agenda' : job.name.trim();
    final doc = pw.Document(title: 'Muestra $slug');
    final W = sp.halfW, H = sp.sheetH;
    final fmt = PdfPageFormat(W * mm, H * mm);

    // 1. Portada
    if (job.coverArt != null) {
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(sp.coverW * mm, sp.coverH * mm),
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.Stack(children: [
          pw.Positioned(left: 0, top: 0, right: 0, bottom: 0, child: _coverFace(0)),
          _sampleWatermark(sp.coverW),
        ]),
      ));
    }

    // 2. Una página de ejemplo por sección
    final groups = _sampleGroups();
    for (final g in groups) {
      final idx = _sampleIndexes(g);
      final label = '${g.label} · ${g.count} ${g.count == 1 ? 'pág.' : 'págs.'}';
      for (final i in idx) {
        doc.addPage(pw.Page(
          pageFormat: fmt,
          margin: pw.EdgeInsets.zero,
          build: (ctx) => pw.SizedBox(
            width: W * mm,
            height: H * mm,
            child: pw.Stack(children: [
              pw.Positioned(left: 0, top: 0, child: _pageWidget(i, i + 1, true)),
              pw.Positioned(left: 0, top: 0, right: 0, bottom: 0, child: _samplePill(label)),
              _sampleWatermark(W),
            ]),
          ),
        ));
      }
    }

    // 3. Resumen
    doc.addPage(_summaryPage(fmt, groups, templateLabel));

    _embedProject(doc);
    return doc.save();
  }

  pw.Page _summaryPage(PdfPageFormat fmt, List<_SampleGroup> groups, String templateLabel) {
    final sc = (sp.halfW / 148.0).clamp(0.6, 1.0).toDouble();
    final pp = job.plannerPages;
    var total = _pageCount;
    if (total.isOdd) total++;
    final sheets = total ~/ 2;

    String period = '';
    if (pp != null && pp.isNotEmpty) {
      final months = <int>[];
      for (final p in pp) {
        final key = p.year * 12 + p.month - 1;
        if (p.month > 0 && !months.contains(key)) months.add(key);
      }
      final year = pp.first.year;
      if (months.isEmpty) {
        period = '$year';
      } else {
        months.sort();
        final a = months.first, b = months.last;
        period = months.length == 12
            ? '$year · 12 meses'
            : '$year · ${months.length} ${months.length == 1 ? 'mes' : 'meses'} (${_monthNames[a % 12]} a ${_monthNames[b % 12]})';
      }
    }

    final ink = PdfColors.grey800;
    pw.Widget kv(String k, String v) => pw.Padding(
          padding: pw.EdgeInsets.only(bottom: 1.4 * mm),
          child: pw.RichText(
            text: pw.TextSpan(children: [
              pw.TextSpan(text: '$k: ', style: pw.TextStyle(font: f.bold, fontSize: 8.5 * sc, color: s.titleFg)),
              pw.TextSpan(text: v, style: pw.TextStyle(font: f.regular, fontSize: 8.5 * sc, color: ink)),
            ]),
          ),
        );
    pw.Widget secLine(_SampleGroup g) => pw.Padding(
          padding: pw.EdgeInsets.only(bottom: 0.9 * mm),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('• ', style: pw.TextStyle(font: f.bold, fontSize: 7 * sc, color: s.accent)),
            pw.Expanded(child: pw.Text(g.label, style: pw.TextStyle(font: f.regular, fontSize: 7 * sc, color: ink))),
            pw.SizedBox(width: 1.5 * mm),
            pw.Text('${g.count}', style: pw.TextStyle(font: f.bold, fontSize: 7 * sc, color: s.titleFg)),
          ]),
        );

    final twoCols = groups.length > 8;
    final half = (groups.length / 2).ceil();
    final sectionsWidget = twoCols
        ? pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Column(children: [for (final g in groups.take(half)) secLine(g)])),
            pw.SizedBox(width: 4 * mm),
            pw.Expanded(child: pw.Column(children: [for (final g in groups.skip(half)) secLine(g)])),
          ])
        : pw.Column(children: [for (final g in groups) secLine(g)]);

    final ruleStep = 7 * mm * sc;
    return pw.Page(
      pageFormat: fmt,
      margin: pw.EdgeInsets.fromLTRB(sp.safeRing * mm, sp.safeTop * mm, sp.safeOuter * mm, sp.safeBottom * mm),
      build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _title('Resumen | de tu agenda', size: 14 * sc),
        pw.SizedBox(height: 3 * mm),
        if (job.name.trim().isNotEmpty) kv('Nombre', job.name.trim()),
        kv('Tamaño', sp.label),
        kv('Total de páginas', '$total · $sheets hojas físicas (a doble cara)'),
        if (period.isNotEmpty) kv('Año / meses', period),
        kv('Plantilla', templateLabel),
        pw.SizedBox(height: 1.5 * mm),
        pw.Text('Secciones incluidas (páginas)',
            style: pw.TextStyle(font: f.bold, fontSize: 8.5 * sc, color: s.titleFg)),
        pw.SizedBox(height: 1.2 * mm),
        sectionsWidget,
        pw.SizedBox(height: 2 * mm),
        pw.Expanded(
          child: pw.Container(
            width: double.infinity,
            padding: pw.EdgeInsets.all(2.5 * mm),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: s.frame, width: 0.8),
              borderRadius: pw.BorderRadius.circular(2 * mm),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Cambios o comentarios',
                  style: pw.TextStyle(font: f.bold, fontSize: 8.5 * sc, color: s.titleFg)),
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
                              border: pw.Border(bottom: pw.BorderSide(color: s.rule, width: 0.4))),
                        ),
                    ],
                  );
                }),
              ),
            ]),
          ),
        ),
        pw.SizedBox(height: 2 * mm),
        pw.Center(
            child: pw.Text(_kBrand,
                style: pw.TextStyle(font: f.regular, fontSize: 6.5 * sc, color: PdfColors.grey600))),
      ]),
    );
  }
}
