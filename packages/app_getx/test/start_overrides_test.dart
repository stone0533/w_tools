import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:w_tools_app_getx/w_tools_app_getx.dart';

void main() {
  testWidgets('start() 参数覆盖 options（initialRoute / theme）', (tester) async {
    final optionsTheme = ThemeData(colorSchemeSeed: Colors.red);
    final overrideTheme = ThemeData(colorSchemeSeed: Colors.blue);
    final app = WApp.options(
      WAppOptions(
        title: 't',
        initialRoute: '/a',
        getPages: [
          GetPage(name: '/a', page: () => const Text('a')),
          GetPage(name: '/b', page: () => const Text('b')),
        ],
        theme: WAppTheme(light: optionsTheme),
      ),
    );

    await app.start(initialRoute: '/b', theme: overrideTheme);
    await tester.pump();

    final material = tester.widget<GetMaterialApp>(find.byType(GetMaterialApp));
    expect(material.initialRoute, '/b');
    expect(material.theme?.colorScheme.primary, overrideTheme.colorScheme.primary);
  });

  testWidgets('start(theme: null) 回落到 options.theme', (tester) async {
    final optionsTheme = ThemeData(colorSchemeSeed: Colors.green);
    final app = WApp.options(
      WAppOptions(
        title: 't',
        home: const Text('home'),
        theme: WAppTheme(light: optionsTheme),
      ),
    );

    await app.start();
    await tester.pump();

    final material = tester.widget<GetMaterialApp>(find.byType(GetMaterialApp));
    expect(material.theme?.colorScheme.primary, optionsTheme.colorScheme.primary);
  });
}
