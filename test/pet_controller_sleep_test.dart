import 'package:dsh_pet_emoji/data/repositories/animation_repository.dart';
import 'package:dsh_pet_emoji/domain/semantic/animation_selector.dart';
import 'package:dsh_pet_emoji/presentation/pet/pet_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 睡觉是个「粘住」的状态：除了点击（或双击、点「叫醒」），谁都不能把她弄醒。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AnimationRepository repository;
  late PetController controller;

  setUp(() async {
    repository = await AnimationRepository.load();
    controller = PetController(
      repository: repository,
      selector: AnimationSelector(repository: repository),
      ambient: false,
    );
  });

  tearDown(() => controller.dispose());

  test('睡眠素材齐全，睡前会先播「开始睡」', () {
    expect(repository.sleepSequence.length, 3);
    controller.toggleSleep();
    expect(controller.sleeping, isTrue);
    expect(controller.current.id, repository.sleepSequence.first.id);
  });

  test('睡着时拖动：位置随人走，动画与睡眠状态都不变', () {
    controller.toggleSleep();
    final sleepingClip = controller.current.id;

    controller.onDragStart();
    expect(controller.sleeping, isTrue, reason: '拖动不该把她吵醒');
    expect(controller.current.id, sleepingClip, reason: '拖动不该换成「被拎起来」');

    controller.onDragEnd();
    expect(controller.sleeping, isTrue, reason: '松手后仍然在睡');
    expect(controller.current.id, sleepingClip, reason: '松手后不该回到待机');
  });

  test('睡觉时点击才叫醒', () {
    controller.toggleSleep();
    expect(controller.sleeping, isTrue);

    controller.onTap();
    expect(controller.sleeping, isFalse);
    // 叫醒会先播「起来」这一段，2.4 秒后才回待机
    expect(controller.current.id, repository.sleepSequence.last.id);
  });

  test('醒着时拖动照旧播「被拎起来」', () {
    controller.onDragStart();
    final dragClip = repository.dragClip;
    if (dragClip != null) {
      expect(controller.current.id, dragClip.id);
    }
    expect(controller.sleeping, isFalse);
  });
}
