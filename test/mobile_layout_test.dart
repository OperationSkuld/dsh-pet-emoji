import 'package:dsh_pet_emoji/app_services.dart';
import 'package:dsh_pet_emoji/data/repositories/animation_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/settings_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/tag_repository.dart';
import 'package:dsh_pet_emoji/platform/pet_window_service.dart';
import 'package:dsh_pet_emoji/presentation/pet/home_shell.dart';
import 'package:dsh_pet_emoji/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 移动端（390×844 刘海屏）的三条硬约束：
/// 1. 顶部控件不能钻到刘海底下；
/// 2. 桌宠页发完消息必须切回对话页，并且收掉键盘；
/// 3. 输入框弹起后，点空白处就能收，不必先发一条。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const notch = 47.0;
  const homeBar = 34.0;

  Future<AppServices> pumpMobile(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = AppServices(
      animations: await AnimationRepository.load(),
      tags: await TagRepository.load(),
      settingsRepository: await SettingsRepository.load(),
    );

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: notch, bottom: homeBar);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeShell(services: services, window: PetWindowService()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return services;
  }

  Future<void> tearDown(
    WidgetTester tester,
    AppServices services,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetPadding();
    tester.view.resetViewInsets();
  }

  testWidgets('异形屏：对话页标题栏与桌宠页标题都落在刘海下面', (tester) async {
    final services = await pumpMobile(tester);

    // 对话页标题栏：品牌名在刘海下方
    final chatTitle = tester.getRect(find.text('大肥鱼').first);
    expect(
      chatTitle.top,
      greaterThanOrEqualTo(notch),
      reason: '标题栏被状态栏/挖孔压住了',
    );

    // 页签栏自己吃底部安全区：文字要落在小白条上方
    final navLabel = tester.getRect(find.text('对话'));
    expect(
      navLabel.bottom,
      lessThanOrEqualTo(844 - homeBar),
      reason: '页签文字压到了底部手势条',
    );

    await tester.tap(find.text('桌宠'));
    await tester.pump(const Duration(milliseconds: 300));

    final petTitle = tester.getRect(find.text('大肥鱼').last);
    expect(
      petTitle.top,
      greaterThanOrEqualTo(notch),
      reason: '桌宠页标题行被刘海压住',
    );

    // 舞台（角色所在区域）也不该顶到刘海
    final stage = tester.getRect(find.byType(FittedBox).last);
    expect(stage.top, greaterThanOrEqualTo(notch));

    await tearDown(tester, services);
  });

  testWidgets('桌宠页发消息：切回对话页并收起键盘', (tester) async {
    final services = await pumpMobile(tester);

    await tester.tap(find.text('桌宠'));
    await tester.pump(const Duration(milliseconds: 300));

    final petInput = find.byType(TextField).last;
    await tester.tap(petInput);
    await tester.pump();
    await tester.enterText(petInput, '我没事，就是有点累');
    await tester.pump();

    // 走键盘上的「发送」键，而不是右下角按钮
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 400));

    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.selectedIndex, 0, reason: '发完消息应该切回对话页');
    expect(
      tester.widget<TextField>(petInput).focusNode?.hasFocus,
      isFalse,
      reason: '切页时应把输入焦点放掉，否则键盘会一直压着对话页',
    );

    await tearDown(tester, services);
  });

  testWidgets('输入框弹起后，点消息区就能收起键盘', (tester) async {
    final services = await pumpMobile(tester);

    final composer = find.byType(TextField).first;
    await tester.tap(composer);
    await tester.pump();
    expect(tester.widget<TextField>(composer).focusNode?.hasFocus, isTrue);

    await tester.tap(find.text('我是大肥鱼，今天想聊点什么？'));
    await tester.pump();
    expect(
      tester.widget<TextField>(composer).focusNode?.hasFocus,
      isFalse,
      reason: '点空白处应收回键盘，不该只能靠发送',
    );

    await tearDown(tester, services);
  });

  testWidgets('键盘弹起时在桌宠页发送，仍然切得回对话页', (tester) async {
    final services = await pumpMobile(tester);

    await tester.tap(find.text('桌宠'));
    await tester.pump(const Duration(milliseconds: 300));

    final petInput = find.byType(TextField).last;
    await tester.tap(petInput);
    await tester.pump();

    // 真机上键盘弹起会占掉约 336px，此时发送按钮必须还在可点区域内
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pump(const Duration(milliseconds: 300));

    final sendButton = find.byIcon(Icons.arrow_upward_rounded).last;
    expect(
      tester.getRect(sendButton).bottom,
      lessThanOrEqualTo(844 - 336),
      reason: '发送按钮被键盘盖住了，用户根本点不到',
    );

    await tester.enterText(petInput, '我没事，就是有点累');
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pump(const Duration(milliseconds: 400));

    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.selectedIndex, 0);

    await tearDown(tester, services);
  });

  testWidgets('键盘弹起时两页都不溢出', (tester) async {
    final services = await pumpMobile(tester);

    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('桌宠'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    await tearDown(tester, services);
  });
}
