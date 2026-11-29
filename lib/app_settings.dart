import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  static const _kFalKey = 'fal_key';
  static const _kFalModel = 'fal_model';
  static const _kScript = 'title_script';
  static const _kTitleStyle = 'title_style';
  static const _kInk = 'ink_hex';
  static const _kAudience = 'audience';
  static const _kArtFrame = 'art_has_frame';
  static const _kArtOpacity = 'art_opacity';
  static const _kTextVeil = 'text_veil';
  static const _kBackX = 'back_offset_x';
  static const _kBackY = 'back_offset_y';

  static const falModels = <String, String>{
    'fal-ai/flux-pro/v1.1': 'Flux Pro 1.1 — mejor calidad, ~4 ¢',
    'fal-ai/flux/dev': 'Flux Dev — más barato, ~2,5 ¢',
    'fal-ai/flux/schnell': 'Flux Schnell — borradores, ~0,3 ¢',
  };

  String falKey;
  String falModel;
  String titleScript; // stylescript · marck · parisienne · sacramento · allura
  String titleStyle; // dual · script · plain
  String inkHex; // color del texto del papel, '' = paleta del estilo
  String audience = 'mujer'; // mujer · hombre · nina · nino · neutro
  bool artHasFrame = false; // el arte de la IA trae su propio marco
  double artOpacity = 1.0; // intensidad del diseño de fondo en páginas con pauta
  double textVeil = 0.0; // velo blanco detrás del texto (0 = sin velo)
  double backOffsetX = 0; // mm, ajuste del reverso (mini agenda)
  double backOffsetY = 0;
  AppSettings({required this.falKey, required this.falModel, this.titleScript = 'stylescript', this.titleStyle = 'dual', this.inkHex = '#6B4A7E'});

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      falKey: p.getString(_kFalKey) ?? '',
      falModel: p.getString(_kFalModel) ?? 'fal-ai/flux-pro/v1.1',
      titleScript: p.getString(_kScript) ?? 'stylescript',
      titleStyle: p.getString(_kTitleStyle) ?? 'dual',
      inkHex: p.getString(_kInk) ?? '#6B4A7E',
    )
      ..audience = p.getString(_kAudience) ?? 'mujer'
      ..artHasFrame = p.getBool(_kArtFrame) ?? false
      ..artOpacity = p.getDouble(_kArtOpacity) ?? 1.0
      ..textVeil = p.getDouble(_kTextVeil) ?? 0.0
      ..backOffsetX = p.getDouble(_kBackX) ?? 0
      ..backOffsetY = p.getDouble(_kBackY) ?? 0;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kFalKey, falKey.trim());
    await p.setString(_kFalModel, falModel);
    await p.setString(_kScript, titleScript);
    await p.setString(_kTitleStyle, titleStyle);
    await p.setString(_kInk, inkHex);
    await p.setString(_kAudience, audience);
    await p.setBool(_kArtFrame, artHasFrame);
    await p.setDouble(_kArtOpacity, artOpacity);
    await p.setDouble(_kTextVeil, textVeil);
    await p.setDouble(_kBackX, backOffsetX);
    await p.setDouble(_kBackY, backOffsetY);
  }

  bool get isConfigured => falKey.trim().isNotEmpty;
}
