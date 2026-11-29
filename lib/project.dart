import 'dart:convert';
import 'dart:typed_data';

/// Versión de la app (se guarda dentro de cada PDF exportado).
const String kAppVersion = '0.18.0';

/// Proyecto de agenda serializable: todo el estado del formulario de Agenda
/// más el arte (imágenes) en base64. Se incrusta en cada PDF exportado como
/// archivo adjunto "agustinita_proyecto.json" para poder reabrirlo después.
/// Nunca incluye la API key de fal.ai.
class AgendaProject {
  static const String kApp = 'agustinita_creator';
  static const String kKind = 'agenda';
  static const int kFormat = 1;

  final String appVersion;

  /// Valores simples (texto, números, bool, listas, mapas).
  final Map<String, dynamic> state;

  /// Arte por ranura: 'interior', 'cover', 'character', 'separator', 'sep1'…'sep12'.
  final Map<String, Uint8List> art;

  AgendaProject({this.appVersion = kAppVersion, required this.state, required this.art});

  String toJsonString() {
    // Imágenes idénticas (misma instancia) se guardan una sola vez.
    final ids = Map<Uint8List, int>.identity();
    final images = <String>[];
    final refs = <String, int>{};
    art.forEach((slot, bytes) {
      var id = ids[bytes];
      if (id == null) {
        id = images.length;
        ids[bytes] = id;
        images.add(base64Encode(bytes));
      }
      refs[slot] = id;
    });
    return jsonEncode(<String, dynamic>{
      'app': kApp,
      'kind': kKind,
      'format': kFormat,
      'appVersion': appVersion,
      'state': state,
      'images': images,
      'art': refs,
    });
  }

  Uint8List toBytes() => Uint8List.fromList(utf8.encode(toJsonString()));

  /// Devuelve null si el texto no es un proyecto de esta app.
  static AgendaProject? tryParse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map || j['app'] != kApp) return null;
      final st = j['state'];
      if (st is! Map) return null;
      final imgs = <Uint8List>[
        for (final s in (j['images'] as List? ?? const [])) base64Decode(s as String),
      ];
      final art = <String, Uint8List>{};
      final refs = j['art'];
      if (refs is Map) {
        refs.forEach((k, v) {
          if (v is int && v >= 0 && v < imgs.length) art[k as String] = imgs[v];
        });
      }
      return AgendaProject(
        appVersion: (j['appVersion'] as String?) ?? '',
        state: Map<String, dynamic>.from(st),
        art: art,
      );
    } catch (_) {
      return null;
    }
  }
}
