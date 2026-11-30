import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_links.dart';
import '../models/app_settings.dart';

/// 设置持久化。API Key 明文存于 SharedPreferences——
/// 见 docs/ARCHITECTURE.md「安全边界」，本项目不引入原生安全存储以保持零额外原生依赖。
class SettingsRepository {
  SettingsRepository._(this._prefs, this._settings);

  final SharedPreferences _prefs;
  AppSettings _settings;

  static const _kApiKey = 'dsh.apiKey';
  static const _kBaseUrl = 'dsh.baseUrl';
  static const _kModel = 'dsh.model';
  static const _kAmbient = 'dsh.ambient';
  static const _kLlmTagging = 'dsh.llmTagging';
  static const _kSemanticPanel = 'dsh.semanticPanel';
  static const _kPetZoom = 'dsh.petZoom';
  /// 兼容旧键：早先存的是 0.8~1.6 的连续缩放。
  static const _kLegacyPetScale = 'dsh.petScale';
  /// 桌宠位置：可用空间内的比例（0..1），窗口缩放时不会跑掉。
  ///
  /// 带 `.v2`：1.2.4 起纵向活动范围从「输入框上方」放开到整个窗口，
  /// 同一个数值代表的落点变了（1 以前是输入框上沿，现在是窗口最下沿），
  /// 而旧范围要靠当时的窗口高度才换算得回来。换算不了就不硬凑，
  /// 换个键让旧值自然失效，一次性回到默认右下角。
  static const _kPetAnchorX = 'dsh.petAnchorX.v2';
  static const _kPetAnchorY = 'dsh.petAnchorY.v2';
  /// 旧键（1.2.3 及以前，比例按「让开输入区」的范围算）。
  static const _kLegacyPetAnchorX = 'dsh.petAnchorX';
  static const _kLegacyPetAnchorY = 'dsh.petAnchorY';
  /// 旧键：存的是绝对像素，窗口变大后桌宠就留在半空，1.2.3 起弃用。
  static const _kPetOffsetX = 'dsh.petOffsetX';
  static const _kPetOffsetY = 'dsh.petOffsetY';
  static const _kPetBackground = 'dsh.petBackground';
  static const _kSpeech = 'dsh.speech';

  AppSettings get value => _settings;

  static Future<SettingsRepository> load() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(
      apiKey: prefs.getString(_kApiKey) ?? '',
      baseUrl: prefs.getString(_kBaseUrl) ?? kDefaultBaseUrl,
      model: prefs.getString(_kModel) ?? kDefaultModel,
      ambientAnimations: prefs.getBool(_kAmbient) ?? true,
      llmSemanticTagging: prefs.getBool(_kLlmTagging) ?? false,
      showSemanticPanel: prefs.getBool(_kSemanticPanel) ?? false,
      petZoom:
          prefs.getDouble(_kPetZoom) ??
          prefs.getDouble(_kLegacyPetScale) ??
          1,
      petAnchorX: prefs.getDouble(_kPetAnchorX) ?? -1,
      petAnchorY: prefs.getDouble(_kPetAnchorY) ?? -1,
      petWindowBackground: PetWindowBackground.parse(
        prefs.getString(_kPetBackground),
      ),
      speechBubble: prefs.getBool(_kSpeech) ?? true,
    );
    return SettingsRepository._(prefs, settings);
  }

  Future<void> save(AppSettings settings) async {
    _settings = settings;
    await Future.wait([
      _prefs.setString(_kApiKey, settings.apiKey),
      _prefs.setString(_kBaseUrl, settings.baseUrl),
      _prefs.setString(_kModel, settings.model),
      _prefs.setBool(_kAmbient, settings.ambientAnimations),
      _prefs.setBool(_kLlmTagging, settings.llmSemanticTagging),
      _prefs.setBool(_kSemanticPanel, settings.showSemanticPanel),
      _prefs.setDouble(_kPetZoom, settings.petZoom),
      _prefs.setDouble(_kPetAnchorX, settings.petAnchorX),
      _prefs.setDouble(_kPetAnchorY, settings.petAnchorY),
      // 旧像素坐标顺手清掉：留着也不会再被读，但免得以后有人当它是有效数据
      _prefs.remove(_kPetOffsetX),
      _prefs.remove(_kPetOffsetY),
      // 旧的比例键同理（活动范围变过，数值不可换算）
      _prefs.remove(_kLegacyPetAnchorX),
      _prefs.remove(_kLegacyPetAnchorY),
      _prefs.setString(_kPetBackground, settings.petWindowBackground.name),
      _prefs.setBool(_kSpeech, settings.speechBubble),
    ]);
  }
}
