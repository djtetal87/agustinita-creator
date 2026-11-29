import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../export.dart';
import '../pdf/fonts.dart';
import '../pdf/pdf_sample_builder.dart';
import 'widgets.dart';

/// Pantalla completa para elegir qué páginas de un PDF van en la muestra para
/// la clienta (miniaturas perezosas, selección automática y creación).
class SamplePickerScreen extends StatefulWidget {
  final Uint8List pdf;
  final int pageCount;
  final String initialName;
  final PdfFonts fonts;
  const SamplePickerScreen(
      {super.key, required this.pdf, required this.pageCount, required this.initialName, required this.fonts});

  @override
  State<SamplePickerScreen> createState() => _SamplePickerScreenState();
}

class _SamplePickerScreenState extends State<SamplePickerScreen> {
  final _selected = <int>{};
  final _thumbs = <int, Uint8List>{};
  final _failed = <int>{};
  final _wanted = <int>[];
  bool _pumping = false;
  bool _disposed = false;
  bool _busy = false;
  String _busyLabel = '';
  double? _progress;
  late final TextEditingController _nameC = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _disposed = true;
    _nameC.dispose();
    super.dispose();
  }

  void _request(int i) {
    if (_thumbs.containsKey(i) || _failed.contains(i) || _wanted.contains(i)) return;
    _wanted.add(i);
    Future.microtask(_pump);
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_wanted.isNotEmpty && !_disposed) {
        // Lo último pedido es lo que está en pantalla ahora.
        final take = <int>[];
        while (_wanted.isNotEmpty && take.length < 6) {
          take.add(_wanted.removeLast());
        }
        take.sort();
        var k = 0;
        try {
          await for (final r in Printing.raster(widget.pdf, pages: take, dpi: 22)) {
            final page = take[k++];
            _thumbs[page] = await r.toPng();
          }
        } catch (_) {}
        for (final p in take) {
          if (!_thumbs.containsKey(p)) _failed.add(p);
        }
        if (!_disposed && mounted) setState(() {});
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _auto() async {
    setState(() {
      _busy = true;
      _busyLabel = 'Analizando páginas…';
      _progress = 0;
    });
    try {
      final picked = await autoSelectPages(
        widget.pdf,
        widget.pageCount,
        cancelled: () => _disposed,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t);
        },
      );
      if (!mounted) return;
      setState(() {
        _selected
          ..clear()
          ..addAll(picked);
      });
      toast(context, '${picked.length} páginas elegidas automáticamente. Ajusta a tu gusto.');
    } catch (e) {
      if (mounted) toast(context, 'No pude analizar el PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    if (_selected.isEmpty) {
      toast(context, 'Elige al menos una página.');
      return;
    }
    setState(() {
      _busy = true;
      _busyLabel = 'Creando muestra…';
      _progress = 0;
    });
    try {
      final name = _nameC.text.trim();
      final bytes = await buildSampleFromPdf(
        source: widget.pdf,
        pages: _selected.toList(),
        totalPages: widget.pageCount,
        clientName: name,
        fonts: widget.fonts,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t);
        },
      );
      var slug = name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      if (slug.isEmpty) slug = 'agenda';
      if (mounted) setState(() => _busy = false);
      final paths = await exportPdfs({'Muestra_$slug.pdf': bytes});
      if (paths != null && mounted) {
        toast(context, 'Muestra exportada.');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) toast(context, 'Error al crear la muestra: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = MediaQuery.of(context).size.width;
    final cols = w < 600 ? 3 : (w < 900 ? 4 : 5);
    return Scaffold(
      appBar: AppBar(title: const Text('Muestra desde un PDF')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _auto,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Selección automática'),
            ),
            OutlinedButton(
              onPressed: _busy || _selected.isEmpty ? null : () => setState(_selected.clear),
              child: const Text('Ninguna'),
            ),
            Text('${_selected.length} seleccionadas', style: Theme.of(context).textTheme.titleSmall),
            Text('de ${widget.pageCount} páginas', style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              Expanded(child: LinearProgressIndicator(value: _progress)),
              const SizedBox(width: 8),
              Text(_busyLabel, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.68),
            itemCount: widget.pageCount,
            itemBuilder: (_, i) {
              final sel = _selected.contains(i);
              final t = _thumbs[i];
              if (t == null) _request(i);
              return GestureDetector(
                onTap: _busy ? null : () => setState(() => sel ? _selected.remove(i) : _selected.add(i)),
                child: Column(children: [
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: sel ? cs.primary : Colors.black26, width: sel ? 3 : 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(fit: StackFit.expand, children: [
                          if (t != null)
                            Image.memory(t, fit: BoxFit.contain, gaplessPlayback: true)
                          else
                            Center(
                                child: _failed.contains(i)
                                    ? const Icon(Icons.broken_image_outlined, color: Colors.black38)
                                    : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                          if (sel)
                            Positioned(
                              top: 4,
                              right: 4,
                              child: CircleAvatar(
                                  radius: 11, backgroundColor: cs.primary, child: Icon(Icons.check, size: 16, color: cs.onPrimary)),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text('${i + 1}',
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
                ]),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _nameC,
                  decoration: const InputDecoration(
                      labelText: 'Nombre de la clienta (opcional)',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(),
                      isDense: true),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _busy || _selected.isEmpty ? null : _create,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Crear muestra'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
