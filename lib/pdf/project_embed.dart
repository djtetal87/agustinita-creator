import 'dart:typed_data';

import 'package:pdf/pdf.dart';
// API de bajo nivel del paquete pdf (no se exporta en pdf.dart).
import 'package:pdf/src/pdf/format/array.dart';
import 'package:pdf/src/pdf/format/base.dart';
import 'package:pdf/src/pdf/format/dict.dart';
import 'package:pdf/src/pdf/format/dict_stream.dart';
import 'package:pdf/src/pdf/format/num.dart';
import 'package:pdf/src/pdf/format/string.dart';
import 'package:pdf/src/pdf/obj/object.dart';

const String kProjectFileName = 'agustinita_proyecto.json';

/// Stream /EmbeddedFile (Flate) con el JSON del proyecto.
class _EmbeddedFileObj extends PdfObject<PdfDictStream> {
  _EmbeddedFileObj(PdfDocument doc, Uint8List data)
      : super(
          doc,
          params: PdfDictStream(
            compress: true,
            encrypt: false,
            data: data,
            values: <String, PdfDataType>{
              '/Type': const PdfName('/EmbeddedFile'),
              '/Subtype': const PdfName('/application/json'),
              '/Params': PdfDict.values(<String, PdfDataType>{
                '/Size': PdfNum(data.length),
              }),
            },
          ),
        );
}

class _FilespecObj extends PdfObject<PdfDict> {
  _FilespecObj(PdfDocument doc, _EmbeddedFileObj file)
      : super(
          doc,
          params: PdfDict.values(<String, PdfDataType>{
            '/Type': const PdfName('/Filespec'),
            '/F': PdfString(Uint8List.fromList(kProjectFileName.codeUnits)),
            '/UF': PdfString(Uint8List.fromList(kProjectFileName.codeUnits)),
            '/Desc': PdfString(Uint8List.fromList('Proyecto de Agustinita Creator'.codeUnits)),
            '/EF': PdfDict.values(<String, PdfDataType>{
              '/F': file.ref(),
              '/UF': file.ref(),
            }),
            '/AFRelationship': const PdfName('/Data'),
          }),
        );
}

/// Árbol de nombres /EmbeddedFiles (un solo par nombre → Filespec).
class _EmbeddedFilesTreeObj extends PdfObject<PdfDict> {
  _EmbeddedFilesTreeObj(PdfDocument doc, _FilespecObj spec)
      : super(
          doc,
          params: PdfDict.values(<String, PdfDataType>{
            '/Names': PdfArray<PdfDataType>(<PdfDataType>[
              PdfString(Uint8List.fromList(kProjectFileName.codeUnits)),
              spec.ref(),
            ]),
          }),
        );
}

/// Incrusta [json] (UTF-8) como adjunto real del PDF y lo enlaza desde el
/// catálogo: /Names /EmbeddedFiles (+ /AF). Llamar antes de `doc.save()`.
void embedProjectFile(PdfDocument doc, Uint8List json) {
  final file = _EmbeddedFileObj(doc, json);
  final spec = _FilespecObj(doc, file);
  final tree = _EmbeddedFilesTreeObj(doc, spec);
  final cat = doc.catalog;
  final names = cat.names;
  if (names != null) {
    // El catálogo ya escribe /Names desde este objeto.
    names.params['/EmbeddedFiles'] = tree.ref();
  } else {
    cat.params['/Names'] = PdfDict.values(<String, PdfDataType>{
      '/EmbeddedFiles': tree.ref(),
    });
  }
  cat.params['/AF'] = PdfArray<PdfDataType>(<PdfDataType>[spec.ref()]);
}
