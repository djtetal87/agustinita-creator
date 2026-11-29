import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../pdf/pdf_image_extractor.dart';

const List<String> kMonthNames = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];
const List<String> kSeasonNames = ['Verano', 'Otoño', 'Invierno', 'Primavera'];

/// Lo que el usuario decidió al rescatar el arte de un PDF.
class RescueChoice {
  final String sepMode; // uno · estacion · propias
  /// rol → imagen. Roles: interior, cover, character, sep:N
  /// (uno: sep:0 · estacion: sep:0..3 · propias: sep:1..12 = mes).
  final Map<String, Uint8List> assigned;
  const RescueChoice(this.sepMode, this.assigned);
}

/// Ranuras de separador disponibles según el modo.
List<String> sepSlots(String mode, int startMonth) {
  if (mode == 'uno') return const ['sep:0'];
  if (mode == 'estacion') return const ['sep:0', 'sep:1', 'sep:2', 'sep:3'];
  // por mes: arranca en el mes de inicio de la agenda
  return [for (var i = 0; i < 12; i++) 'sep:${((startMonth - 1 + i) % 12) + 1}'];
}

String roleLabel(String role, String mode) {
  switch (role) {
    case 'none':
      return 'No usar';
    case 'interior':
      return 'Marco interior';
    case 'cover':
      return 'Portada';
    case 'character':
      return 'Personaje';
  }
  final n = int.tryParse(role.substring(4)) ?? 0;
  if (mode == 'uno') return 'Separador de mes (único)';
  if (mode == 'estacion') return 'Separador · ${kSeasonNames[n.clamp(0, 3).toInt()]}';
  return 'Separador · ${kMonthNames[(n - 1).clamp(0, 11).toInt()]}';
}

String normalizeSepMode(String m) => m == 'estacion' || m == 'uno' ? m : 'propias';

Future<RescueChoice?> showRescueDialog(
  BuildContext context, {
  required List<RescuedImage> images,
  required int pageCount,
  required String currentMode,
  required int startMonth,
}) {
  final guessed = guessRoles(images, pageCount);
  final nSep = guessed.where((r) => r == 'sep').length;
  var mode = nSep == 0
      ? normalizeSepMode(currentMode)
      : nSep == 1
          ? 'uno'
          : nSep == 4
              ? 'estacion'
              : 'propias';
  List<String> assign(List<String> roles, String m) {
    final slots = sepSlots(m, startMonth);
    var k = 0;
    return [
      for (final r in roles)
        if (r == 'sep' || r.startsWith('sep:')) (k < slots.length ? slots[k++] : 'none') else r,
    ];
  }

  var roles = assign(guessed, mode);

  return showDialog<RescueChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      final fixed = ['none', 'interior', 'cover', 'character'];
      final options = [...fixed, ...sepSlots(mode, startMonth)];
      return AlertDialog(
        title: const Text('Arte rescatado del PDF'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              'Encontré ${images.length} imagen${images.length == 1 ? '' : 'es'} grande${images.length == 1 ? '' : 's'}. '
              'Elige para qué usar cada una (ya puse una sugerencia).',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Text('Separadores:'),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: mode,
                  items: const [
                    DropdownMenuItem(value: 'uno', child: Text('Un diseño para todos los meses')),
                    DropdownMenuItem(value: 'estacion', child: Text('4 por estación')),
                    DropdownMenuItem(value: 'propias', child: Text('Uno por mes (propios)')),
                  ],
                  onChanged: (v) => setS(() {
                    mode = v ?? mode;
                    roles = assign(roles, mode);
                  }),
                ),
              ),
            ]),
            const Divider(),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: images.length,
                itemBuilder: (_, i) {
                  final im = images[i];
                  final value = options.contains(roles[i]) ? roles[i] : 'none';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          color: Colors.grey.shade200,
                          width: 64,
                          height: 88,
                          child: Image.memory(im.bytes, fit: BoxFit.contain, cacheWidth: 200),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            '${im.width}×${im.height}'
                            '${im.pageRefs > 0 ? ' · en ${im.pageRefs} pág.' : ''}'
                            '${im.firstPage > 0 ? ' (desde la ${im.firstPage})' : ''}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          DropdownButton<String>(
                            isExpanded: true,
                            value: value,
                            items: [
                              for (final o in options)
                                DropdownMenuItem(value: o, child: Text('Usar como: ${roleLabel(o, mode)}')),
                            ],
                            onChanged: (v) => setS(() => roles[i] = v ?? 'none'),
                          ),
                        ]),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final out = <String, Uint8List>{};
              for (var i = 0; i < images.length; i++) {
                if (roles[i] != 'none') out[roles[i]] = images[i].bytes;
              }
              Navigator.of(ctx).pop(RescueChoice(mode, out));
            },
            child: const Text('Usar este arte'),
          ),
        ],
      );
    }),
  );
}
