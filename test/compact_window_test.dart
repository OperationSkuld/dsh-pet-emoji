import 'package:dsh_pet_emoji/app_services.dart';
import 'package:dsh_pet_emoji/data/repositories/animation_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/settings_repository.dart';
import 'package:dsh_pet_emoji/data/repositories/tag_repository.dart';
import 'package:dsh_pet_emoji/platform/pet_window_service.dart';
import 'package:dsh_pet_emoji/presentation/pet/compact_pet_page.dart';
import 'package:dsh_pet_emoji/presentation/theme/app_theme.dart';
import 'package:dsh_pet_emoji/presentation/widgets/pet_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 桌面小窗的排版约束：一屏看全，永远不出现滚动条。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('桌面小窗：基准尺寸与最小尺寸下都不滚动、不溢出', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = AppServices(
      animations: await AnimationRepository.load(),
      tags: await TagRepository.load(),
      settingsRepository: await SettingsRepository.load(),
    );

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = PetWindowService.compactSize;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: CompactPetPage(
          services: services,
          window: PetWindowService(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.byType(SingleChildScrollView),
      findsNothing,
      reason: '小窗的舞台不该再是可滚动的——滚动条意味着有内容被藏起来',
    );
    expect(tester.takeException(), isNull);

    void expectPetInside(Size window) {
      final rect = tester.getRect(find.byType(PetView));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(window.width));
      expect(rect.bottom, lessThanOrEqualTo(window.height));
    }

    // 1× 倍率下桌宠必须完整落在基准尺寸里（这就是窗口被调大的理由）
    expectPetInside(PetWindowService.compactSize);
    expect(
      PetWindowService.compactSize.height,
      greaterThanOrEqualTo(560),
      reason: '气泡 + 本体 + 标签 + 操作条 + 输入框，468 高装不下',
    );

    // 缩到最小尺寸：整体等比缩小，仍然不滚动、不溢出
    tester.view.physicalSize = PetWindowService.compactMinimumSize;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expectPetInside(PetWindowService.compactMinimumSize);

    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
