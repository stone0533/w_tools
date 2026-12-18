import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_core/w_tools_core.dart';

void main() {
  group('WDebounce / WThrottle', () {
    test('WDebounce 连续调用只执行最后一次，可取消', () async {
      var count = 0;
      final debounce = WDebounce(() => count++, duration: const Duration(milliseconds: 30));

      debounce();
      debounce();
      debounce();
      expect(debounce.isPending, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(count, 1);

      debounce();
      debounce.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(count, 1);
    });

    test('WThrottle 窗口内只执行第一次，窗口结束后恢复', () async {
      var count = 0;
      final throttle = WThrottle(() => count++, duration: const Duration(milliseconds: 50));

      throttle();
      throttle();
      expect(throttle.isThrottled, isTrue);
      expect(count, 1);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(throttle.isThrottled, isFalse);
      throttle();
      expect(count, 2);
    });
  });

  final wux = WUx();

  group('WUx - nextFrame / 平滑滚动', () {
    testWidgets('nextFrame 在下一帧执行', (tester) async {
      var called = false;
      WUx().nextFrame(() => called = true);
      expect(called, isFalse);
      tester.binding.scheduleFrame();
      await tester.pump();
      await tester.pump();
      expect(called, isTrue);
    });

    testWidgets('smoothScrollToTop/Bottom：未挂载不抛，挂载后滚到边界', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      // 未挂载：直接返回，不抛异常
      await WUx().smoothScrollToTop(controller);
      await WUx().smoothScrollToBottom(controller);

      await tester.pumpWidget(
        MaterialApp(
          home: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemBuilder: (context, index) => SizedBox(height: 50, child: Text('$index')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.jumpTo(controller.position.maxScrollExtent);
      final scrollUp = WUx().smoothScrollToTop(controller);
      await tester.pumpAndSettle();
      await scrollUp;
      expect(controller.offset, 0);

      final scrollDown = WUx().smoothScrollToBottom(controller);
      await tester.pumpAndSettle();
      await scrollDown;
      expect(controller.offset, controller.position.maxScrollExtent);
    });
  });

  group('WUx - delay 延迟执行', () {
    test('延迟后执行', () async {
      int callCount = 0;
      await wux.delay(() => callCount++, duration: 30);
      expect(callCount, 1);
    });

    test('等待异步回调完成后再结束 Future', () async {
      var done = false;
      await wux.delay(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        done = true;
      });
      expect(done, isTrue);
    });
  });

  group('WUx - duration 校验', () {
    test('delay 负数 duration 返回失败的 Future', () async {
      await expectLater(
        WUx().delay(() {}, duration: -1),
        throwsArgumentError,
      );
    });
  });

  group('WUx - 静态常量', () {
    test('defaultCurve / defaultDuration / fastDuration / slowDuration', () {
      expect(WUx.defaultCurve, isNotNull);
      expect(WUx.defaultDuration, const Duration(milliseconds: 300));
      expect(WUx.fastDuration, const Duration(milliseconds: 150));
      expect(WUx.slowDuration, const Duration(milliseconds: 500));
    });
  });
}
