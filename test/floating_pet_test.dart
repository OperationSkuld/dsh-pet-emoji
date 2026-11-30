import 'package:dsh_pet_emoji/app.dart';
import 'package:dsh_pet_emoji/app_services.dart';
import 'package:dsh_pet_emoji/data/repositories/animation_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/settings_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/tag_repository.dart';
import 'package:dsh_pet_emoji/platform/pet_window_service.dart';
import 'package:dsh_pet_emoji/presentation/chat/widgets/composer.dart';
import 'package:dsh_pet_emoji/presentation/pet/pet_bubble.dart';
import 'package:dsh_pet_emoji/presentation/widgets/pet_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 宽屏（桌面）布局的集成用例。
///
/// 单独成文件是有意的：同一个测试进程里第二次 pumpWidget 整个 App 会卡住
/// （GIF 解码 + 定时器叠加），拆开后 `flutter test` 会给每个文件独立 isolate。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('桌宠浮在最上层、可拖动，表情库点选后回主界面播放', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = AppServices(
      animations: await AnimationRepository.load(),
      tags: await TagRepository.load(),
      settingsRepository: await SettingsRepository.load(),
    );

    tester.view.physicalSize = const Size(1120, 780);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      DshPetApp(services: services, window: PetWindowService()),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 1) 右侧固定的桌宠侧栏已经移除
    expect(find.text('本地语义驱动'), findsNothing);

    // 2) 桌宠可在窗口内任意拖动，并记住位置
    final idleId = services.animations.idleClip.id;
    expect(services.pet.current.id, idleId, reason: '启动后先待机');

    final pet = find.byType(PetView).first;

    // 初始位置：右下角贴边。20px 留白那版用户反馈「离边太远」，
    // 现在角色的右边缘要压在窗口右边缘上。
    final home = tester.getRect(pet);
    expect(
      (home.right - 1120).abs(),
      lessThan(2),
      reason: '初始位置应贴右边缘，实际 right=${home.right}',
    );

    // 但脚下必须让开输入卡片：角色手势区是不透明的，压上去会吃掉发送按钮的点击
    final composer = tester.getRect(find.byType(Composer));
    expect(
      home.overlaps(composer),
      isFalse,
      reason: '桌宠压住了输入框：pet=$home composer=$composer',
    );

    // 操作条排在角色下面单独占位：既不压角色，也不压输入框
    final toolbar = tester.getRect(
      find
          .ancestor(of: find.byTooltip('摸摸'), matching: find.byType(Wrap))
          .first,
    );
    expect(
      toolbar.top - home.bottom,
      greaterThanOrEqualTo(9),
      reason: '操作条压住了角色：toolbar=$toolbar pet=$home',
    );
    expect(
      toolbar.bottom,
      lessThanOrEqualTo(composer.top),
      reason: '操作条压住了输入框：toolbar=$toolbar composer=$composer',
    );
    // 并且与角色共用一条中线——换素材改变角色宽度后要实时重新居中
    expect(
      (toolbar.center.dx - home.center.dx).abs(),
      lessThan(2),
      reason: '操作条没有居中在角色正下方：toolbar=${toolbar.center} '
          'pet=${home.center}',
    );

    // 3) 拉大窗口 → 桌宠仍在右下角（位置按比例存，不是像素）
    tester.view.physicalSize = const Size(1360, 940);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    final resized = tester.getRect(find.byType(PetView).first);
    expect(
      (resized.right - 1360).abs(),
      lessThan(2),
      reason: '窗口变大后没有贴右边，实际 right=${resized.right}',
    );
    final resizedComposer = tester.getRect(find.byType(Composer));
    expect(
      resized.overlaps(resizedComposer),
      isFalse,
      reason: '窗口变大后压住了输入框：pet=$resized composer=$resizedComposer',
    );
    expect(
      resizedComposer.top - resized.bottom,
      inInclusiveRange(30, 70),
      reason: '窗口变大后没有贴住底部，实际 bottom=${resized.bottom} '
          '输入框 top=${resizedComposer.top}',
    );

    // 气泡是浮在角色上方的，不参与尺寸：说一句话不该把桌宠顶起来
    final beforeSay = tester.getRect(find.byType(PetView).first);
    services.pet.say('早呀，今天想聊点什么？');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    final afterSay = tester.getRect(find.byType(PetView).first);
    expect(
      (afterSay.top - beforeSay.top).abs(),
      lessThan(1),
      reason: '冒气泡把桌宠顶起来了：before=$beforeSay after=$afterSay',
    );
    final bubble = tester.getRect(find.byType(PetBubbleHost));
    expect(
      bubble.bottom,
      lessThanOrEqualTo(afterSay.top + 0.5),
      reason: '气泡压住了角色：bubble=$bubble pet=$afterSay',
    );
    services.pet.clearBubble();
    await tester.pump();

    final before = tester.getTopLeft(pet);
    await tester.drag(pet, const Offset(-320, -260));
    // 不能用 pumpAndSettle：GIF 持续产帧，永远 settle 不了
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    final after = tester.getTopLeft(pet);
    expect(after.dx, lessThan(before.dx));
    expect(after.dy, lessThan(before.dy));
    expect(services.settings.hasPetAnchor, isTrue, reason: '位置应写回设置');
    expect(
      services.settings.petAnchorX,
      lessThan(1),
      reason: '拖到中间后不该还是「贴右边」的比例',
    );

    // 4) 表情库里点一张卡片 → 关闭表情库，主界面的桌宠开始播这一段
    final beforeGallery = services.pet.current.id;

    await tester.tap(find.byTooltip('表情库').hitTestable().first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(GridView), findsOneWidget, reason: '表情库应已打开');

    // 直接点缩略图：PetView 没有点击回调时不再吞事件，应该穿透到卡片的 InkWell
    final thumb = find
        .descendant(of: find.byType(GridView), matching: find.byType(PetView))
        .first;
    await tester.tap(thumb);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(GridView), findsNothing, reason: '应已回到主界面');
    // play() 会同时换片段与气泡，用它确认「是表情库触发的那一次播放」
    expect(services.pet.bubble, services.pet.current.name);
    expect(
      services.pet.current.id,
      isNot(beforeGallery),
      reason: '桌宠应换上新动画',
    );

    // 换了素材（宽度可能不同）之后，脚下一排按钮仍然居中在角色正下方
    final petAfter = tester.getRect(find.byType(PetView).first);
    final toolbarAfter = tester.getRect(
      find
          .ancestor(of: find.byTooltip('摸摸'), matching: find.byType(Wrap))
          .first,
    );
    expect(
      (toolbarAfter.center.dx - petAfter.center.dx).abs(),
      lessThan(2),
      reason: '换素材后操作条没跟着重新居中：toolbar=${toolbarAfter.center} '
          'pet=${petAfter.center}',
    );
    expect(
      toolbarAfter.top - petAfter.bottom,
      greaterThanOrEqualTo(9),
      reason: '换素材后操作条压住了角色：toolbar=$toolbarAfter pet=$petAfter',
    );

    // 5) 拖动范围是整个窗口：一直往下拖，能落到窗口最下沿
    //    （以前纵向范围减掉了输入区 163，角色拖到输入框上沿就到底了）
    final beforeDown = tester.getRect(find.byType(PetView).first);
    await tester.drag(find.byType(PetView).first, const Offset(0, 500));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    final dropped = tester.getRect(find.byType(PetView).first);
    expect(
      dropped.top - beforeDown.top,
      greaterThan(150),
      reason: '往下拖不动：before=$beforeDown after=$dropped',
    );
    final droppedToolbar = tester.getRect(
      find
          .ancestor(of: find.byTooltip('摸摸'), matching: find.byType(Wrap))
          .first,
    );
    expect(
      (droppedToolbar.bottom - 940).abs(),
      lessThan(2),
      reason: '没有落到窗口最下沿：toolbar.bottom=${droppedToolbar.bottom}',
    );
    expect(
      services.settings.petAnchorY,
      closeTo(1, 0.01),
      reason: '拖到底应存成「贴下」的比例',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
