import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Imagen rescatada de un PDF (lista para mostrar / usar como arte).
class RescuedImage {
  final int objNum;
  final Uint8List bytes; // PNG o JPEG
  final int width;
  final int height;
  final int pageRefs; // en cuántas páginas aparece
  final int firstPage; // primera página (1 = primera), 0 = desconocido
  const RescuedImage({
    required this.objNum,
    required this.bytes,
    required this.width,
    required this.height,
    required this.pageRefs,
    required this.firstPage,
  });
}

/// Resultado de analizar un PDF.
class PdfScan {
  final String? projectJson; // proyecto incrustado (si lo tiene)
  final List<RescuedImage> images;
  final int pageCount;
  const PdfScan({this.projectJson, this.images = const [], this.pageCount = 0});
}

class _Obj {
  final int num;
  final String dict;
  final int start; // inicio de los datos del stream
  final int end; // fin (exclusivo)
  final bool isStream;
  const _Obj(this.num, this.dict, this.start, this.end, this.isStream);
}

final RegExp _objRx = RegExp(r'(\d+)\s+(\d+)\s+obj\b');

/// Recorre el archivo buscando `N G obj << ... >> stream ... endstream`.
/// Los índices del String (latin1) coinciden con los de los bytes.
Map<int, _Obj> _scanObjects(String s) {
  final out = <int, _Obj>{};
  final n = s.length;
  var i = 0;
  while (i < n) {
    final it = _objRx.allMatches(s, i).iterator;
    if (!it.moveNext()) break;
    final m = it.current;
    final num = int.parse(m.group(1)!);
    var j = m.end;
    while (j < n && _isWs(s.codeUnitAt(j))) {
      j++;
    }
    if (j + 1 < n && s.codeUnitAt(j) == 0x3c && s.codeUnitAt(j + 1) == 0x3c) {
      // diccionario con << >> balanceados (saltando strings entre paréntesis)
      var depth = 0;
      var k = j;
      while (k < n) {
        final c = s.codeUnitAt(k);
        if (c == 0x3c && k + 1 < n && s.codeUnitAt(k + 1) == 0x3c) {
          depth++;
          k += 2;
        } else if (c == 0x3e && k + 1 < n && s.codeUnitAt(k + 1) == 0x3e) {
          depth--;
          k += 2;
          if (depth == 0) break;
        } else if (c == 0x28) {
          var d = 1;
          k++;
          while (k < n && d > 0) {
            final c2 = s.codeUnitAt(k);
            if (c2 == 0x5c) {
              k += 2;
              continue;
            }
            if (c2 == 0x28) d++;
            if (c2 == 0x29) d--;
            k++;
          }
        } else {
          k++;
        }
      }
      final dictText = s.substring(j, k > n ? n : k);
      var p = k;
      while (p < n && _isWs(s.codeUnitAt(p))) {
        p++;
      }
      if (s.startsWith('stream', p)) {
        p += 6;
        if (s.startsWith('\r\n', p)) {
          p += 2;
        } else if (p < n && (s.codeUnitAt(p) == 0x0a || s.codeUnitAt(p) == 0x0d)) {
          p += 1;
        }
        var e = s.indexOf('endstream', p);
        if (e < 0) e = n;
        var end = e;
        if (end > p && s.codeUnitAt(end - 1) == 0x0a) end--;
        if (end > p && s.codeUnitAt(end - 1) == 0x0d) end--;
        out[num] = _Obj(num, dictText, p, end, true);
        i = e + 9;
        continue;
      }
      out[num] = _Obj(num, dictText, 0, 0, false);
      i = k;
    } else {
      i = m.end;
    }
  }
  return out;
}

bool _isWs(int c) => c == 0x20 || c == 0x0a || c == 0x0d || c == 0x09 || c == 0x0c || c == 0x00;

int? _geti(String d, String key) {
  final m = RegExp('/$key\\s+(\\d+)').firstMatch(d);
  return m == null ? null : int.parse(m.group(1)!);
}

List<String> _filters(String d) {
  final m = RegExp(r'/Filter\s*(\[[^\]]*\]|/\w+)').firstMatch(d);
  if (m == null) return const [];
  return RegExp(r'/(\w+)').allMatches(m.group(1)!).map((x) => x.group(1)!).toList();
}

Uint8List? _inflate(Uint8List b) {
  try {
    return Uint8List.fromList(ZLibCodec().decode(b));
  } catch (_) {
    return null;
  }
}

class _Decoded {
  final bool isJpeg;
  final Uint8List data; // JPEG tal cual, o píxeles crudos 8 bits
  final int nc; // canales (solo crudo)
  const _Decoded(this.isJpeg, this.data, this.nc);
}

/// Decodifica el stream de un objeto imagen. null si no se soporta.
_Decoded? _decodeImage(Uint8List file, _Obj o, int w, int h) {
  final d = o.dict;
  final bpc = _geti(d, 'BitsPerComponent') ?? 8;
  final csm = RegExp(r'/ColorSpace\s*(/\w+|\[[^\]]*\]|\d+\s+\d+\s+R)').firstMatch(d);
  final cs = csm?.group(1) ?? '';
  final fl = _filters(d);
  var raw = Uint8List.sublistView(file, o.start, o.end);
  final isDct = fl.isNotEmpty && fl.last == 'DCTDecode';
  for (final f in isDct ? fl.sublist(0, fl.length - 1) : fl) {
    if (f != 'FlateDecode') return null; // LZW, ASCII85… no soportados
    final r = _inflate(raw);
    if (r == null) return null;
    raw = r;
  }
  if (isDct) {
    if (cs.contains('CMYK')) return null;
    return _Decoded(true, Uint8List.fromList(raw), 3);
  }
  final pred = _geti(d, 'Predictor');
  if (pred != null && pred >= 10) return null;
  if (bpc != 8) return null;
  int nc;
  if (cs.contains('DeviceRGB')) {
    nc = 3;
  } else if (cs.contains('DeviceGray')) {
    nc = 1;
  } else if (raw.length == w * h * 3) {
    nc = 3;
  } else if (raw.length == w * h) {
    nc = 1;
  } else {
    return null;
  }
  if (raw.length < w * h * nc) return null;
  return _Decoded(false, Uint8List.fromList(Uint8List.sublistView(raw, 0, w * h * nc)), nc);
}

int _fnv(Uint8List b) {
  var h = 0x811c9dc5;
  for (var i = 0; i < b.length; i++) {
    h = ((h ^ b[i]) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// Busca el proyecto incrustado por esta app (objeto /EmbeddedFile con JSON).
String? _findProject(Uint8List file, Map<int, _Obj> objs) {
  for (final o in objs.values) {
    if (!o.isStream || !RegExp(r'/Type\s*/EmbeddedFile').hasMatch(o.dict)) continue;
    try {
      var raw = Uint8List.sublistView(file, o.start, o.end);
      final fl = _filters(o.dict);
      var ok = true;
      for (final f in fl) {
        if (f == 'FlateDecode') {
          final r = _inflate(raw);
          if (r == null) {
            ok = false;
            break;
          }
          raw = r;
        } else {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      final text = utf8.decode(raw);
      if (text.contains('"app":"agustinita_creator"') || text.contains('"app": "agustinita_creator"')) {
        return text;
      }
    } catch (_) {}
  }
  return null;
}

/// Páginas en orden (recorriendo /Pages → /Kids).
List<int> _pageOrder(Map<int, _Obj> objs) {
  final pagesRx = RegExp(r'/Type\s*/Pages(?![A-Za-z])');
  final pageRx = RegExp(r'/Type\s*/Page(?![A-Za-z])');
  final out = <int>[];
  void walk(int n, int depth) {
    final o = objs[n];
    if (o == null || depth > 20) return;
    if (pagesRx.hasMatch(o.dict)) {
      final k = RegExp(r'/Kids\s*\[([^\]]*)\]').firstMatch(o.dict);
      if (k != null) {
        for (final x in RegExp(r'(\d+)\s+\d+\s+R').allMatches(k.group(1)!)) {
          walk(int.parse(x.group(1)!), depth + 1);
        }
      }
    } else {
      out.add(n);
    }
  }

  for (final o in objs.values) {
    if (pagesRx.hasMatch(o.dict) && !o.dict.contains('/Parent')) walk(o.num, 0);
  }
  if (out.isEmpty) {
    for (final o in objs.values) {
      if (!o.isStream && pageRx.hasMatch(o.dict) && !pagesRx.hasMatch(o.dict)) out.add(o.num);
    }
  }
  return out;
}

/// Objetos referenciados en /Resources /XObject de una página (mejor esfuerzo).
Set<int> _xobjectRefs(String pageDict, Map<int, _Obj> objs) {
  var res = pageDict;
  final rm = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
  if (rm != null) res = objs[int.parse(rm.group(1)!)]?.dict ?? pageDict;
  final refRx = RegExp(r'(\d+)\s+\d+\s+R');
  final xm = RegExp(r'/XObject\s*<<(.*?)>>', dotAll: true).firstMatch(res);
  if (xm != null) {
    return {for (final x in refRx.allMatches(xm.group(1)!)) int.parse(x.group(1)!)};
  }
  final xi = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R').firstMatch(res);
  if (xi != null) {
    final inner = objs[int.parse(xi.group(1)!)]?.dict ?? '';
    return {for (final x in refRx.allMatches(inner)) int.parse(x.group(1)!)};
  }
  return <int>{};
}

/// Analiza un PDF: devuelve el proyecto incrustado si existe; si no, las
/// imágenes grandes rescatadas. Pensada para correr en un isolate (`compute`).
PdfScan scanPdf(Uint8List file) {
  final s = latin1.decode(file);
  final objs = _scanObjects(s);
  final project = _findProject(file, objs);
  final pages = _pageOrder(objs);
  if (project != null) return PdfScan(projectJson: project, pageCount: pages.length);

  // objetos imagen y máscaras (/SMask) que no son arte por sí mismas
  final imgNums = <int>[];
  final masks = <int>{};
  for (final o in objs.values) {
    if (o.isStream && RegExp(r'/Subtype\s*/Image').hasMatch(o.dict)) {
      imgNums.add(o.num);
      final sm = RegExp(r'/SMask\s+(\d+)').firstMatch(o.dict);
      if (sm != null) masks.add(int.parse(sm.group(1)!));
    }
  }
  imgNums.sort();

  // en qué páginas aparece cada imagen
  final pagesOf = <int, List<int>>{for (final n in imgNums) n: <int>[]};
  var anyRef = false;
  for (var idx = 0; idx < pages.length; idx++) {
    for (final r in _xobjectRefs(objs[pages[idx]]!.dict, objs)) {
      final l = pagesOf[r];
      if (l != null) {
        l.add(idx + 1);
        anyRef = true;
      }
    }
  }
  // respaldo: contar referencias "N G R" en todos los diccionarios
  final fallback = <int, int>{};
  if (!anyRef && imgNums.isNotEmpty) {
    final all = StringBuffer();
    for (final o in objs.values) {
      if (!o.isStream || !o.dict.contains('/Subtype')) all.write('${o.dict}\n');
    }
    final text = all.toString();
    for (final n in imgNums) {
      fallback[n] = RegExp('(?<![0-9])$n\\s+\\d+\\s+R').allMatches(text).length;
    }
  }

  final result = <RescuedImage>[];
  final seen = <String, int>{}; // hash → índice en result
  for (final n in imgNums) {
    if (masks.contains(n)) continue;
    final o = objs[n]!;
    final w = _geti(o.dict, 'Width') ?? 0;
    final h = _geti(o.dict, 'Height') ?? 0;
    if (w <= 0 || h <= 0) continue;
    if ((w < 200 && h < 200) || (w < 32 || h < 32)) continue;
    final dec = _decodeImage(file, o, w, h);
    if (dec == null) continue;
    final key = '${dec.isJpeg}:${w}x$h:${dec.data.length}:${_fnv(dec.data)}';
    final refPages = pagesOf[n]!;
    final refCount = anyRef ? refPages.length : (fallback[n] ?? 0);
    final first = refPages.isEmpty ? 0 : refPages.first;
    final dupIdx = seen[key];
    if (dupIdx != null) {
      final prev = result[dupIdx];
      result[dupIdx] = RescuedImage(
        objNum: prev.objNum,
        bytes: prev.bytes,
        width: prev.width,
        height: prev.height,
        pageRefs: prev.pageRefs + refCount,
        firstPage: prev.firstPage == 0 ? first : (first == 0 ? prev.firstPage : (first < prev.firstPage ? first : prev.firstPage)),
      );
      continue;
    }
    Uint8List? out;
    try {
      out = dec.isJpeg ? dec.data : _toPng(file, objs, o, dec, w, h);
    } catch (_) {
      out = null;
    }
    if (out == null) continue;
    seen[key] = result.length;
    result.add(RescuedImage(
      objNum: n,
      bytes: out,
      width: w,
      height: h,
      pageRefs: refCount,
      firstPage: first,
    ));
  }
  return PdfScan(images: result, pageCount: pages.length);
}

/// Píxeles crudos (+ /SMask si es útil) → PNG.
Uint8List? _toPng(Uint8List file, Map<int, _Obj> objs, _Obj o, _Decoded dec, int w, int h) {
  var nc = dec.nc;
  var pixels = dec.data;
  final sm = RegExp(r'/SMask\s+(\d+)').firstMatch(o.dict);
  if (sm != null) {
    final mo = objs[int.parse(sm.group(1)!)];
    if (mo != null && mo.isStream && _geti(mo.dict, 'Width') == w && _geti(mo.dict, 'Height') == h) {
      final md = _decodeImage(file, mo, w, h);
      if (md != null && !md.isJpeg && md.nc == 1) {
        var opaque = true;
        for (var i = 0; i < md.data.length; i++) {
          if (md.data[i] != 255) {
            opaque = false;
            break;
          }
        }
        if (!opaque) {
          final rgba = Uint8List(w * h * 4);
          for (var i = 0; i < w * h; i++) {
            if (nc == 3) {
              rgba[i * 4] = pixels[i * 3];
              rgba[i * 4 + 1] = pixels[i * 3 + 1];
              rgba[i * 4 + 2] = pixels[i * 3 + 2];
            } else {
              rgba[i * 4] = pixels[i];
              rgba[i * 4 + 1] = pixels[i];
              rgba[i * 4 + 2] = pixels[i];
            }
            rgba[i * 4 + 3] = md.data[i];
          }
          pixels = rgba;
          nc = 4;
        }
      }
    }
  }
  final image = img.Image.fromBytes(width: w, height: h, bytes: pixels.buffer, numChannels: nc);
  return Uint8List.fromList(img.encodePng(image));
}

// ---------- Adivinar el rol de cada imagen ----------

/// Roles: 'none', 'interior', 'cover', 'character', 'sep' (separador genérico;
/// la pantalla lo convierte en una ranura según el modo de separadores).
List<String> guessRoles(List<RescuedImage> imgs, int pageCount) {
  final roles = List<String>.filled(imgs.length, 'none');
  if (imgs.isEmpty) return roles;
  // marco interior: la más repetida (vertical y en ≥3 páginas)
  var top = 0;
  for (var i = 1; i < imgs.length; i++) {
    if (imgs[i].pageRefs > imgs[top].pageRefs) top = i;
  }
  if (imgs[top].pageRefs >= 3 && imgs[top].height > imgs[top].width) roles[top] = 'interior';
  // personaje: casi cuadrada
  var hasChar = false;
  for (var i = 0; i < imgs.length; i++) {
    if (roles[i] != 'none' || hasChar || imgs[i].pageRefs < 1) continue;
    final ratio = imgs[i].width / imgs[i].height;
    if (ratio >= 0.85 && ratio <= 1.15) {
      roles[i] = 'character';
      hasChar = true;
    }
  }
  // resto, por orden de aparición
  final rest = <int>[
    for (var i = 0; i < imgs.length; i++)
      if (roles[i] == 'none' && imgs[i].pageRefs > 0) i,
  ]..sort((a, b) {
      final fa = imgs[a].firstPage == 0 ? imgs[a].objNum : imgs[a].firstPage;
      final fb = imgs[b].firstPage == 0 ? imgs[b].objNum : imgs[b].firstPage;
      return fa.compareTo(fb);
    });
  var coverDone = false;
  for (final i in rest) {
    final im = imgs[i];
    if (im.pageRefs >= 2) {
      roles[i] = 'sep';
    } else if (!coverDone && (pageCount == 1 || im.firstPage == pageCount || im.firstPage == 1)) {
      roles[i] = 'cover';
      coverDone = true;
    } else {
      roles[i] = 'sep';
    }
  }
  return roles;
}
