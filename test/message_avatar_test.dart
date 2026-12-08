import 'package:dsh_pet_emoji/core/app_links.dart';
import 'package:dsh_pet_emoji/data/models/chat_message.dart';
import 'package:dsh_pet_emoji/presentation/chat/widgets/message_bubble.dart';
import 'package:dsh_pet_emoji/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 回复左侧的头像必须是应用里那一张品牌图，
/// 而不是 🐳 这类「看起来像」的通用 emoji。
void main() {
  Future<void> pumpBubble(WidgetTester tester, ChatRole role) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MessageBubble(
            message: ChatMessage(
              id: 'm-1',
              role: role,
              content: '嗯，我在。',
              createdAt: DateTime(2026, 12, 8),
            ),
            tagLabelOf: (tagId) => tagId,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('助手回复左侧是品牌图，不再是 emoji', (tester) async {
    await pumpBubble(tester, ChatRole.assistant);

    final images = find.byType(Image);
    expect(images, findsOneWidget, reason: '助手气泡左侧应有一个头像');

    final image = tester.widget<Image>(images);
    expect(
      (image.image as AssetImage).assetName,
      kBrandIconPath,
      reason: '头像应与标题栏、欢迎页、启动图标用同一张图',
    );
    expect(image.semanticLabel, '大肥鱼');
    expect(find.text('🐳'), findsNothing);
  });

  testWidgets('用户气泡不带头像', (tester) async {
    await pumpBubble(tester, ChatRole.user);
    expect(find.byType(Image), findsNothing);
  });
}
