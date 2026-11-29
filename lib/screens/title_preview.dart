import 'package:flutter/material.dart';

import '../pdf/fonts.dart' show scriptFamilies, scriptScales;

/// Vista previa de cómo se ven los títulos en el PDF (misma lógica que
/// AgendaBuilder._title): doble fuente = primera palabra Poppins Bold + resto
/// en la cursiva elegida.
class TitlePreviewCard extends StatelessWidget {
  final String script; // stylescript · marck · ...
  final String titleStyle; // dual · script · plain
  final String inkHex;
  const TitlePreviewCard({super.key, required this.script, required this.titleStyle, required this.inkHex});

  Color get _ink {
    var h = inkHex.replaceAll('#', '').trim();
    if (h.length == 6) h = 'FF$h';
    final v = int.tryParse(h, radix: 16);
    return v == null || h.length != 8 ? const Color(0xFF6B4A7E) : Color(v);
  }

  Widget _title(String t, double size) {
    final color = _ink;
    final plain = TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: size, color: color);
    final scr = TextStyle(
        fontFamily: scriptFamilies[script] ?? 'StyleScript',
        fontSize: size * (scriptScales[script] ?? 1.4),
        color: color);
    switch (titleStyle) {
      case 'plain':
        return Text(t, style: plain, textAlign: TextAlign.center);
      case 'script':
        return Text(t, style: scr, textAlign: TextAlign.center);
      default:
        final parts = t.trim().split(RegExp(r'\s+'));
        final a = parts.length > 1 ? parts.first : '';
        final b = parts.length > 1 ? parts.sublist(1).join(' ') : t;
        return Text.rich(
          TextSpan(children: [
            if (a.isNotEmpty) TextSpan(text: '$a ', style: plain),
            TextSpan(text: b, style: scr),
          ]),
          textAlign: TextAlign.center,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _ink;
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(children: [
          Text('Vista previa', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.black54)),
          const SizedBox(height: 8),
          _title('Enero 2027', 24),
          const SizedBox(height: 6),
          _title('Cumpleaños de Agustina', 18),
          const SizedBox(height: 8),
          Text('Aa Bb Cc 123',
              style: TextStyle(
                  fontFamily: titleStyle == 'plain' ? 'Poppins' : (scriptFamilies[script] ?? 'StyleScript'),
                  fontWeight: titleStyle == 'plain' ? FontWeight.w700 : null,
                  fontSize: 20 * (titleStyle == 'plain' ? 1.0 : (scriptScales[script] ?? 1.4)),
                  color: color)),
        ]),
      ),
    );
  }
}
