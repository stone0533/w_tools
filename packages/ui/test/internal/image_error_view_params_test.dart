import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_ui/w_tools_ui.dart';

Widget _host(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: SizedBox(width: 320, height: 200, child: child)),
    ),
  );
}

void main() {
  testWidgets('WImageErrorView.retryLabel 覆盖默认重试文案', (tester) async {
    await tester.pumpWidget(
      _host(
        WImageErrorView(
          error: const WImageError('x', WImageErrorKind.network),
          onRetry: () {},
          retryLabel: '再试一次',
        ),
      ),
    );

    expect(find.text('再试一次'), findsOneWidget);
  });

  testWidgets('WImageErrorView.showAction: false 时不显示重试按钮，错误文案仍在', (tester) async {
    await tester.pumpWidget(
      _host(
        WImageErrorView(
          error: const WImageError('x', WImageErrorKind.network),
          onRetry: () {},
          showAction: false,
        ),
      ),
    );

    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(Text), findsOneWidget);
  });
}
