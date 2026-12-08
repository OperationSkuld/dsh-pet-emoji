import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_services.dart';
import '../../platform/pet_window_service.dart';
import '../balance/balance_sheet.dart';
import '../chat/chat_page.dart';
import '../gallery/gallery_page.dart';
import '../settings/settings_page.dart';
import '../theme/app_theme.dart';
import '../widgets/tag_chip.dart';
import 'compact_pet_page.dart';
import 'floating_pet.dart';
import 'pet_stage.dart';

/// 应用外壳。
///
/// - 宽屏（桌面）：对话铺满整窗，桌宠是浮在最上层、可在窗口内任意拖动的一只；
///   右侧不再有固定的桌宠侧栏。
/// - 窄屏（移动端）：底部双页签「对话 / 桌宠」。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.services, required this.window});

  final AppServices services;
  final PetWindowService window;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final TextEditingController _miniInput = TextEditingController();

  @override
  void dispose() {
    _miniInput.dispose();
    super.dispose();
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          services: widget.services,
          onToggleCompact: widget.services.isDesktop ? _enterCompact : null,
        ),
      ),
    );
  }

  /// 表情库点选后会自行 pop，并回传 `true` 表示「已开始播放」。
  /// 窄屏此时切到桌宠页签，否则动画播在看不见的地方。
  Future<void> _openGallery() async {
    final played = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => GalleryPage(services: widget.services),
      ),
    );
    if (!mounted || played != true) return;
    final wide =
        MediaQuery.sizeOf(context).width >= 1000 && widget.services.isDesktop;
    if (!wide && _tab != 1) setState(() => _tab = 1);
  }

  void _openBalance() => showBalanceSheet(context, widget.services);

  Future<void> _enterCompact() async {
    final settings = widget.services.settings;
    await widget.window.enterCompact(settings);
    if (!mounted) return;
    try {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (context, animation, secondaryAnimation) =>
              CompactPetPage(services: widget.services, window: widget.window),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } finally {
      // 无论怎么退出，都要把窗口还原成有边框、可缩放的完整窗口，
      // 否则标题栏会一直消失、布局停在 384 宽的小窗排版。
      await widget.window.exitCompact();
    }
  }

  Future<void> _sendFromPetTab() async {
    final text = _miniInput.text.trim();
    if (text.isEmpty) return;
    _miniInput.clear();
    // 发完就留在桌宠页：回复直接以气泡冒在角色头顶，用户能同时看到
    // 表情动作和那句话。切到对话页会把「桌宠」这件产品本身藏起来。
    // 键盘仍然要收，不然气泡和角色被键盘压掉大半。
    FocusManager.instance.primaryFocus?.unfocus();
    await widget.services.chat.send(text);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000 && widget.services.isDesktop;
        if (wide) {
          return Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: ChatPage(
                    services: widget.services,
                    onOpenSettings: _openSettings,
                    onOpenBalance: _openBalance,
                    onOpenGallery: _openGallery,
                    onToggleCompactWindow: _enterCompact,
                  ),
                ),
                FloatingPet(
                  services: widget.services,
                  onOpenBalance: _openBalance,
                  onOpenGallery: _openGallery,
                ),
              ],
            ),
          );
        }

        // 移动端统一管住系统栏：状态栏透明、图标用深色，页面内容（白色标题栏 /
        // 渐变桌宠页）一直铺到屏幕顶边，靠 SafeArea 把控件让到挖孔下面。
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: Colors.white,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: Scaffold(
            body: IndexedStack(
              index: _tab,
              children: [
                ChatPage(
                  services: widget.services,
                  onOpenSettings: _openSettings,
                  onOpenBalance: _openBalance,
                  onOpenGallery: _openGallery,
                  onToggleCompactWindow: widget.services.isDesktop
                      ? _enterCompact
                      : null,
                  compact: constraints.maxWidth < 520,
                ),
                _PetTab(
                  services: widget.services,
                  controller: _miniInput,
                  onSend: _sendFromPetTab,
                  onOpenBalance: _openBalance,
                  onOpenGallery: _openGallery,
                ),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (index) {
                FocusManager.instance.primaryFocus?.unfocus();
                if (_tab != index) setState(() => _tab = index);
              },
              height: 62,
              backgroundColor: Colors.white,
              indicatorColor: AppColors.primarySoft,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline_rounded, size: 20),
                  selectedIcon: Icon(
                    Icons.chat_bubble_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  label: '对话',
                ),
                NavigationDestination(
                  icon: Icon(Icons.pets_outlined, size: 20),
                  selectedIcon: Icon(
                    Icons.pets_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  label: '桌宠',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PetTab extends StatelessWidget {
  const _PetTab({
    required this.services,
    required this.controller,
    required this.onSend,
    required this.onOpenBalance,
    required this.onOpenGallery,
  });

  final AppServices services;
  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onOpenBalance;
  final VoidCallback onOpenGallery;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.stageGradient),
      // 渐变铺到屏幕最顶边，控件让到刘海/挖孔下面；minimum 兜住没有 padding
      // 的机型，免得标题行贴着状态栏。
      child: SafeArea(
        minimum: const EdgeInsets.only(top: 6),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  const Text(
                    '大肥鱼',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  const SoftTag('语义表情桌宠'),
                  const Spacer(),
                  IconButton(
                    onPressed: onOpenGallery,
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    tooltip: '表情库',
                  ),
                ],
              ),
            ),
            Expanded(
              // 和桌面小窗一致：舞台整体等比缩放，装不下就缩，不滚动。
              // 点舞台空白处也收键盘——手机上没有「点外面」的空白，容易卡住。
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: PetStage(
                      pet: services.pet,
                      tags: services.tags,
                      zoom: services.settings.normalizedPetZoom,
                      onBalance: onOpenBalance,
                      onGallery: onOpenGallery,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        onTapOutside: (_) =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        decoration: const InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: '和她说句话…',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: onSend,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(34, 34),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
