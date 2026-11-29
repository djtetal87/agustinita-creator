import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Guarda un PDF: en Mac abre el diálogo "Guardar como"; en iPad lo escribe
/// en Documentos y abre la hoja de compartir (Archivos, AirDrop, WhatsApp).
Future<String?> exportPdf(Uint8List bytes, String suggestedName) async {
  if (!kIsWeb && Platform.isMacOS) {
    final loc = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: const [XTypeGroup(label: 'PDF', extensions: ['pdf'])],
    );
    if (loc == null) return null;
    await File(loc.path).writeAsBytes(bytes);
    return loc.path;
  }
  final dir = await getApplicationDocumentsDirectory();
  final f = File('${dir.path}/$suggestedName');
  await f.writeAsBytes(bytes);
  // iPad exige un origen para la hoja de compartir.
  await Share.shareXFiles([XFile(f.path)],
      text: suggestedName, sharePositionOrigin: const Rect.fromLTWH(40, 80, 200, 200));
  return f.path;
}

/// Exporta varios PDF de una vez: en Mac pide carpeta destino; en iPad/iPhone
/// los escribe en Documentos y abre UNA sola hoja de compartir con todos.
Future<List<String>?> exportPdfs(Map<String, Uint8List> files) async {
  if (!kIsWeb && Platform.isMacOS) {
    final dir = await getDirectoryPath(confirmButtonText: 'Guardar aquí');
    if (dir == null) return null;
    final out = <String>[];
    for (final e in files.entries) {
      final f = File('$dir/${e.key}');
      await f.writeAsBytes(e.value);
      out.add(f.path);
    }
    return out;
  }
  final dir = await getApplicationDocumentsDirectory();
  final xs = <XFile>[];
  final out = <String>[];
  for (final e in files.entries) {
    final f = File('${dir.path}/${e.key}');
    await f.writeAsBytes(e.value);
    xs.add(XFile(f.path));
    out.add(f.path);
  }
  await Share.shareXFiles(xs,
      text: files.keys.join(', '), sharePositionOrigin: const Rect.fromLTWH(40, 80, 200, 200));
  return out;
}

/// Elige una imagen (foto de referencia).
Future<Uint8List?> pickImage() async {
  if (!kIsWeb && Platform.isIOS) {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600);
    if (x == null) return null;
    return x.readAsBytes();
  }
  final x = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: 'Imágenes', extensions: ['png', 'jpg', 'jpeg', 'heic', 'webp']),
  ]);
  if (x == null) return null;
  return x.readAsBytes();
}

/// Elige varias imágenes a la vez (sin reducir tamaño en iOS: son diseños para imprimir).
Future<List<Uint8List>> pickImages() async {
  if (!kIsWeb && Platform.isIOS) {
    final xs = await ImagePicker().pickMultiImage();
    return [for (final x in xs) await x.readAsBytes()];
  }
  final xs = await openFiles(acceptedTypeGroups: const [
    XTypeGroup(label: 'Imágenes', extensions: ['png', 'jpg', 'jpeg', 'heic', 'webp']),
  ]);
  return [for (final x in xs) await x.readAsBytes()];
}

/// Elige una imagen a tamaño completo (para impresión).
Future<Uint8List?> pickImageFull() async {
  if (!kIsWeb && Platform.isIOS) {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null) return null;
    return x.readAsBytes();
  }
  final x = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: 'Imágenes', extensions: ['png', 'jpg', 'jpeg', 'heic', 'webp']),
  ]);
  if (x == null) return null;
  return x.readAsBytes();
}

/// Elige un PDF anterior (Mac e iPad/iPhone con el selector de archivos del sistema).
Future<Uint8List?> pickPdf() async {
  final x = await openFile(acceptedTypeGroups: const [
    XTypeGroup(
      label: 'PDF',
      extensions: ['pdf'],
      mimeTypes: ['application/pdf'],
      uniformTypeIdentifiers: ['com.adobe.pdf'],
    ),
  ]);
  if (x == null) return null;
  return x.readAsBytes();
}
