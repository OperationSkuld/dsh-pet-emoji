import '../../core/app_links.dart';

/// 桌宠窗口背景策略。Windows 桌面合成不支持逐像素透明时的降级方案。
enum PetWindowBackground {
  card('圆角卡片', '始终可用，浅色卡片 + 投影'),
  transparent('尝试透明', '依赖平台合成能力，Windows 可能退化为卡片');

  const PetWindowBackground(this.label, this.description);

  final String label;
  final String description;

  static PetWindowBackground parse(Object? raw) => raw == 'transparent'
      ? PetWindowBackground.transparent
      : PetWindowBackground.card;
}

/// 用户设置。API Key 以明文存放于 SharedPreferences，详见 docs/ARCHITECTURE.md「安全」。
class AppSettings {
  const AppSettings({
    this.apiKey = '',
    this.baseUrl = kDefaultBaseUrl,
    this.model = kDefaultModel,
    this.ambientAnimations = true,
    this.llmSemanticTagging = false,
    this.showSemanticPanel = false,
    this.petZoom = 1,
    this.petAnchorX = -1,
    this.petAnchorY = -1,
    this.petWindowBackground = PetWindowBackground.card,
    this.speechBubble = true,
  });

  final String apiKey;
  final String baseUrl;
  final String model;

  /// 空闲时自动播放氛围动画。
  final bool ambientAnimations;

  /// 用 DeepSeek 辅助打标（会多消耗一次极小的请求）。
  final bool llmSemanticTagging;

  /// 对话页显示「语义标签」调试面板。
  final bool showSemanticPanel;

  /// 桌宠显示倍率：1× 为素材原生尺寸（与 WebM 母版同像素），0.5× 为半尺寸。
  ///
  /// 只允许这两档，避免半像素缩放把画面插值糊掉——见 [normalizedPetZoom]。
  final double petZoom;

  /// 浮动桌宠在窗口里的位置，用**可用空间的比例**表示：0 = 贴左/上，1 = 贴右/下。
  ///
  /// 存比例而不是像素是有意的：桌宠可以拖动，但窗口尺寸随时会变（用户拉伸、
  /// 进/出「桌面小窗」、切倍率、换素材改变角色尺寸）。存像素的话，右下角的
  /// 桌宠在窗口放大后会停在半空；存比例则始终留在同一个角落。
  ///
  /// -1 表示还没拖过，固定贴右下角。
  final double petAnchorX;
  final double petAnchorY;
  final PetWindowBackground petWindowBackground;

  /// 桌宠是否冒气泡转述回复。
  final bool speechBubble;

  bool get isConfigured => apiKey.trim().isNotEmpty;

  /// 可选的显示倍率。0.5 是降采样、1 是原生像素，两者都清晰。
  ///
  /// 不再提供 2×：全屏放大在桌面上没有实际用途，而且会把窗口撑得很占地方。
  /// 历史存过 2 的用户会被 [normalizedPetZoom] 吸附到 1。
  static const List<double> petZoomSteps = [0.5, 1];

  /// 把历史遗留的任意值（0.8~1.6 连续缩放、旧版 1/2/3）吸附到最近的一档。
  double get normalizedPetZoom {
    var best = petZoomSteps.first;
    for (final step in petZoomSteps) {
      if ((step - petZoom).abs() < (best - petZoom).abs()) best = step;
    }
    return best;
  }

  /// 是否已经记录过浮动位置。
  bool get hasPetAnchor => petAnchorX >= 0 && petAnchorY >= 0;

  AppSettings copyWith({
    String? apiKey,
    String? baseUrl,
    String? model,
    bool? ambientAnimations,
    bool? llmSemanticTagging,
    bool? showSemanticPanel,
    double? petZoom,
    double? petAnchorX,
    double? petAnchorY,
    PetWindowBackground? petWindowBackground,
    bool? speechBubble,
  }) {
    return AppSettings(
      apiKey: apiKey ?? this.apiKey,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      ambientAnimations: ambientAnimations ?? this.ambientAnimations,
      llmSemanticTagging: llmSemanticTagging ?? this.llmSemanticTagging,
      showSemanticPanel: showSemanticPanel ?? this.showSemanticPanel,
      petZoom: petZoom ?? this.petZoom,
      petAnchorX: petAnchorX ?? this.petAnchorX,
      petAnchorY: petAnchorY ?? this.petAnchorY,
      petWindowBackground: petWindowBackground ?? this.petWindowBackground,
      speechBubble: speechBubble ?? this.speechBubble,
    );
  }
}
