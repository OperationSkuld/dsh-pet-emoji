import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../data/models/app_settings.dart';
import '../theme/app_theme.dart';
import '../widgets/pet_view.dart';
import 'pet_bubble.dart';

/// 浮动桌宠：悬浮在对话界面之上，可在窗口内任意拖动。
///
/// 取代了早先右侧固定 336px 的桌宠侧栏——对话区因此拿到整窗宽度。
///
/// 位置按**可用空间的比例**保存（`petAnchorX/Y`，0 = 贴左/上，1 = 贴右/下），
/// 不是像素坐标：窗口拉大、缩小、进/出小窗、切倍率之后，桌宠还是待在同一角落，
/// 而不是停在原来那串像素上（那样窗口一变它就吊在半空了）。
///
/// 交互：
///   - 拖动本体：整只宠物跟着走，拖的时候播「被拎起来」的表情；
///   - 单击：摸摸；双击：哄睡 / 叫醒；睡着时拖动不打断睡眠；
///   - 悬停：在角色脚下浮出一排小按钮（摸摸 / 睡 / 余额 / 缩放 / 表情库）。
class FloatingPet extends StatefulWidget {
  const FloatingPet({
    super.key,
    required this.services,
    this.onOpenBalance,
    this.onOpenGallery,
  });

  final AppServices services;
  final VoidCallback? onOpenBalance;
  final VoidCallback? onOpenGallery;

  @override
  State<FloatingPet> createState() => _FloatingPetState();
}

class _FloatingPetState extends State<FloatingPet> {
  /// 贴边时保留的可用宽度余量。
  ///
  /// 这里的 20 是「角色边缘」到目标边缘的距离——PetView 已经裁掉了画布上的
  /// 透明留白，所以摆出来就是眼睛看到的 20，不会被素材边距放大。
  static const double _margin = 20;

  /// 角色到气泡的间距。
  static const double _gapAbovePet = 20;

  /// 角色到脚下操作条的间距。
  ///
  /// 操作条原来是叠在角色脚上的（为了做到「贴底角」），结果盖住了裙摆，
  /// 现在改成排在角色下面真正占位；这 10 加上 PetView 自带的投影，
  /// 眼睛看到的就是「按钮在影子下面一点」，不会压到角色。
  static const double _gapBelowPet = 10;

  /// 底部输入区的高度，**只用于算默认落点**，不再限制拖动范围。
  ///
  /// 浮动桌宠与对话页共用同一个 Stack：输入卡片 113 + 底部提示 24 + 内边距 18
  /// 合计 155（1120×780 与 1000×620 实测一致），再加 8 的视觉间隙。
  /// 默认停在这里之上，免得一启动就压在发送按钮上——角色的手势区是不透明的，
  /// 压上去会把点击全吃掉。用户自己往下拖是对他意愿的尊重，不做阻拦。
  static const double _bottomReserve = 163;

  final GlobalKey _contentKey = GlobalKey();

  /// 位置比例：0 = 贴左/上，1 = 贴右/下。默认贴右下角。
  Offset _anchor = const Offset(1, 1);

  /// 用户有没有自己摆过位置。
  ///
  /// 没摆过时纵向不用 [_anchor]，而是每帧按「贴下、让开输入区」现算——
  /// 拖动范围既然是整个窗口，锚点 1 就等于窗口最下沿，默认落点必须另算。
  bool _customized = false;

  /// 角色 + 操作条这一块的尺寸（不含气泡，气泡是浮层）。
  ///
  /// 首帧只是估值，之后由 [_measure] 用真实尺寸覆盖；它决定纵向还能上移多少，
  /// 量错了会看到桌宠「跳一下」。
  Size _content = const Size(250, 330);
  Size _viewport = Size.zero;
  bool _hovering = false;
  bool _dragging = false;

  AppServices get _services => widget.services;

  double get _zoom => _services.settings.normalizedPetZoom;

  /// 浮动块的宽度：至少容得下气泡（240），但不超过窗口可用宽度。
  ///
  /// 气泡与操作条都以角色为中心居中，所以取两者的较大值即可。
  double get _columnWidth {
    final limit = math.max(160.0, _viewport.width - _margin * 2);
    return math.min(math.max(_petWidth, 240.0), limit);
  }

  /// 角色本体在当前倍率下的目标宽度，并兜底不超过窗口可用宽度。
  double get _petWidth {
    final rect = _services.pet.current.contentRect;
    final natural = kPetNativeWidth * rect.width * _zoom;
    final limit = math.max(120.0, _viewport.width - _margin * 2);
    return math.min(natural, limit);
  }

  /// 本体在列内居中带来的水平偏移。
  ///
  /// 列宽由气泡（最小 240）决定，可能比本体宽；贴右时要补回这半个差值，
  /// 否则贴边的是列、角色右边还差一截。
  double get _petInsetX => math.max(0.0, (_columnWidth - _petWidth) / 2);

  /// 横向活动范围以**本体**为准：本体左右边缘能贴到窗口两边。
  double get _travelX => math.max(0.0, _viewport.width - _petWidth);

  /// 纵向活动范围：**整个窗口**。
  ///
  /// 以前这里减掉了 [_bottomReserve]，角色拖到输入框上沿就到底了，看着像
  /// 「下半截拖不进去」。现在只按这一块的高度算，整块能一直落到窗口最下沿；
  /// 默认落点另算（见 [_dockedAnchorY]），两件事分开。
  double get _travelY => math.max(0.0, _viewport.height - _content.height);

  /// 没被摆过位置时的纵向锚点：贴下，但让开底部输入区。
  ///
  /// 换算成比例而不是像素，这样窗口变高变矮它都跟着走，始终停在输入框上沿。
  double get _dockedAnchorY {
    final travel = _travelY;
    if (travel <= 0) return 1;
    return ((travel - _bottomReserve) / travel).clamp(0.0, 1.0).toDouble();
  }

  /// 实际生效的锚点：摆过就用存下来的，没摆过就每帧算默认落点。
  Offset get _effectiveAnchor =>
      Offset(_anchor.dx, _customized ? _anchor.dy : _dockedAnchorY);

  /// 这一块的左上角——每帧由锚点和当前尺寸算出来，不落成像素坐标。
  ///
  /// 所以窗口一变，它就顺着比例重新落回同一个角落；气泡是浮层，不影响这里。
  Offset get _columnTopLeft => Offset(
    _effectiveAnchor.dx * _travelX - _petInsetX,
    _effectiveAnchor.dy * _travelY,
  );

  @override
  void initState() {
    super.initState();
    final settings = _services.settings;
    if (settings.hasPetAnchor) {
      _anchor = Offset(
        settings.petAnchorX.clamp(0.0, 1.0).toDouble(),
        settings.petAnchorY.clamp(0.0, 1.0).toDouble(),
      );
      _customized = true;
    }
    _services.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    _services.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() => setState(() {});

  /// 量出「角色 + 操作条」这一块的尺寸，位置靠它算贴底与可移动范围。
  ///
  /// 量的是列本身，气泡不在里面——所以对话冒气泡不会触发重新定位。
  void _measure() {
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final size = box.size;
    if (size == _content) return;
    // 布局期不能直接 setState，挪到帧末。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _content = size);
    });
  }

  void _startDrag() {
    setState(() => _dragging = true);
    _services.pet.onDragStart();
  }

  void _updateDrag(Offset delta) {
    final next = _columnTopLeft + delta;
    final petLeft = next.dx + _petInsetX;
    setState(() {
      // 一旦动过，就按用户放的位置存，默认落点不再参与。
      _customized = true;
      _anchor = Offset(
        _travelX > 0
            ? (petLeft.clamp(0.0, _travelX) / _travelX).toDouble()
            : _anchor.dx,
        _travelY > 0
            ? (next.dy.clamp(0.0, _travelY) / _travelY).toDouble()
            : _anchor.dy,
      );
    });
  }

  Future<void> _endDrag() async {
    setState(() => _dragging = false);
    _services.pet.onDragEnd();
    await _services.updateSettings(
      _services.settings.copyWith(
        petAnchorX: _anchor.dx,
        petAnchorY: _anchor.dy,
      ),
    );
  }

  /// 按 [AppSettings.petZoomSteps] 的档位步进，避免出现非整数倍率。
  Future<void> _stepZoom(int delta) async {
    final steps = AppSettings.petZoomSteps;
    final index = steps.indexOf(_zoom);
    final next = (index + delta).clamp(0, steps.length - 1);
    if (next == index) return;
    await _services.updateSettings(
      _services.settings.copyWith(petZoom: steps[next]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final pos = _columnTopLeft;

        return Stack(
          children: [
            Positioned(
              left: pos.dx,
              // 用 bottom 而不是 top：只给 left/bottom 时 Stack 不会限制高度，
              // 内容（气泡变高、换更大的素材）向上生长，永远不会 overflow。
              bottom: math.max(
                0.0,
                _viewport.height - (pos.dy + _content.height),
              ),
              child: MouseRegion(
                onEnter: (_) => setState(() => _hovering = true),
                onExit: (_) => setState(() => _hovering = false),
                child: AnimatedBuilder(
                  animation: _services.pet,
                  builder: (context, _) {
                    _measure();
                    return KeyedSubtree(
                      key: _contentKey,
                      child: SizedBox(
                        // 宽度必须显式给定：Positioned 只给 left/top 时，
                        // Stack 不会给子树任何宽度约束，Column 会被撑成无限宽。
                        width: _columnWidth,
                        // 气泡**浮在**角色上方，不是 Column 里的一行。
                        //
                        // 它是这里唯一尺寸会突变的东西（来一句话就高一截）。
                        // 放进 Column 的话，整列高度一变，按比例算出来的位置就跟
                        // 着变——桌宠没被拖到角落时，每句话都会让它上下蹦一下。
                        // 挪成浮层之后列高只跟角色和操作条有关，气泡向上长，
                        // 角色纹丝不动。
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              // 角色与操作条共用同一条中线：换素材导致角色
                              // 宽度变化时，脚下的按钮跟着实时重新居中。
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                _buildPetBody(),
                                const SizedBox(height: _gapBelowPet),
                                _buildToolbar(),
                              ],
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              // 列高 + 间距 = 角色头顶再往上 20，与改版前一致
                              bottom: _content.height + _gapAbovePet,
                              child: PetBubbleHost(text: _services.pet.bubble),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 角色本体：可拖动、可点击。
  Widget _buildPetBody() {
    final pet = _services.pet;
    return MouseRegion(
      cursor: _dragging
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: pet.onTap,
        onDoubleTap: pet.toggleSleep,
        onPanStart: (_) => _startDrag(),
        onPanUpdate: (details) => _updateDrag(details.delta),
        onPanEnd: (_) => _endDrag(),
        onPanCancel: _endDrag,
        child: SizedBox(
          width: _petWidth,
          child: PetView(clip: pet.current, zoom: _zoom, showShadow: true),
        ),
      ),
    );
  }

  /// 角色脚下的操作条。
  ///
  /// 它排在角色下面**真正占位**（不叠在脚上），所以按钮不会盖住裙摆；
  /// 透明时也留着位置，免得悬停时整只桌宠上下跳。拖动时先收起——那时指针
  /// 被拖动手势接管，按钮既点不到、又挡在脚下。
  Widget _buildToolbar() {
    final visible = _hovering && !_dragging;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 140),
      child: IgnorePointer(
        ignoring: !visible,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            _PetAction(
              icon: Icons.pan_tool_alt_outlined,
              tooltip: '摸摸',
              onTap: _services.pet.onTap,
            ),
            _PetAction(
              icon: _services.pet.sleeping
                  ? Icons.wb_sunny_outlined
                  : Icons.bedtime_outlined,
              tooltip: _services.pet.sleeping ? '叫醒' : '睡一觉',
              onTap: _services.pet.toggleSleep,
            ),
            _PetAction(
              icon: Icons.zoom_out_rounded,
              tooltip: '缩小',
              onTap: _zoom <= AppSettings.petZoomSteps.first
                  ? null
                  : () => _stepZoom(-1),
            ),
            _PetAction(
              icon: Icons.zoom_in_rounded,
              tooltip: '放大',
              onTap: _zoom >= AppSettings.petZoomSteps.last
                  ? null
                  : () => _stepZoom(1),
            ),
            if (widget.onOpenBalance != null)
              _PetAction(
                icon: Icons.account_balance_wallet_outlined,
                tooltip: '余额',
                onTap: widget.onOpenBalance,
              ),
            if (widget.onOpenGallery != null)
              _PetAction(
                icon: Icons.grid_view_rounded,
                tooltip: '表情库',
                onTap: widget.onOpenGallery,
              ),
          ],
        ),
      ),
    );
  }
}

class _PetAction extends StatelessWidget {
  const _PetAction({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              icon,
              size: 15,
              color: enabled ? AppColors.textSecondary : AppColors.border,
            ),
          ),
        ),
      ),
    );
  }
}
