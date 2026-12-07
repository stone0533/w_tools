import 'dart:io';

import 'package:test/test.dart';
import 'package:w_tools_cli/src/catalog/catalog.dart';

import '../../tool/gen_catalog.dart' as gen;

void main() {
  test('catalog.g.dart 与 catalog/components.yaml 一致', () {
    final committed = File('lib/src/catalog/catalog.g.dart').readAsStringSync();
    expect(
      committed,
      gen.generate(Directory.current.path),
      reason: '改了 catalog/components.yaml 之后要跑 `dart run tool/gen_catalog.dart`',
    );
  });

  test('capabilities 覆盖且只覆盖消费入口包', () {
    expect(capabilitySummaries.keys.toSet(), <String>{
      'w_tools_core',
      'w_tools_async',
      'w_tools_async_ui',
      'w_tools_ui',
      'w_tools_form',
      'w_tools_api',
      'w_tools_toast',
      'w_tools_app_getx',
      'w_tools_map_google',
      'w_tools_qr',
    });
    expect(capabilitySummaries['w_tools_async'], contains('WAsyncController'));
  });

  test('components.md 表格包含层级列', () {
    final text = File('../../docs/modules/components.md').readAsStringSync();
    expect(text, contains('| 组件 | 子包 | 层级 | 用来做什么 |'));
    expect(text, contains('| `WAsyncSection` | async_ui | app |'));
  });

  test('别名唯一，能按名字精确查找', () {
    final seen = <String>{};
    for (final entry in catalog) {
      for (final name in entry.names) {
        expect(seen.add(name.toLowerCase()), isTrue, reason: '重复别名：$name');
      }
    }
    expect(catalog.length, greaterThan(20));
    expect(findComponent('WImage'), isNotNull);
    expect(findComponent('wimage'), isNotNull);
  });

  test('toJson 带齐 AI 需要的字段', () {
    final json = catalog.first.toJson();
    expect(json['name'], isNotEmpty);
    expect(json['names'], isA<List<Object?>>());
    expect(json['package'], startsWith('w_tools_'));
    expect(json['useFor'], isNotEmpty);
    expect(json['import'], startsWith('package:'));
    expect(json['docs'], contains('docs/modules/'));
  });

  test('按用途/反例关键词能搜到', () {
    final dialog = searchComponents('下拉');
    expect(dialog.map((e) => e.names.first), contains('WFormDropdown'));
    final image = searchComponents('Image.network');
    expect(image.map((e) => e.names.first), contains('WImage'));
  });

  test('components.md 的 §1~§9 表格由 YAML 生成（不能手改）', () {
    final docs = File('../../docs/modules/components.md');
    if (!docs.existsSync()) return;
    expect(
      docs.readAsStringSync(),
      gen.generateDocs(Directory.current.path),
      reason: '改了 catalog/components.yaml 之后要跑 `dart run tool/gen_catalog.dart`',
    );
  });

  test('components.md 里出现的每个名字都能被 explain 找到', () {
    final docs = File('../../docs/modules/components.md');
    if (!docs.existsSync()) return;
    final names = <String>{};
    for (final line in docs.readAsLinesSync()) {
      if (!line.startsWith('|')) continue;
      final cells = line.split('|');
      if (cells.length < 3) continue;
      final first = cells[1].trim();
      if (!first.startsWith('`')) continue;
      for (final m in RegExp(r'`([^`]+)`').allMatches(first)) {
        names.add(m.group(1)!.replaceAll('*', '').trim());
      }
    }
    expect(names, isNotEmpty);
    for (final name in names) {
      expect(
        findComponent(name),
        isNotNull,
        reason: 'components.md 推荐了 $name，但 catalog / explain 找不到它',
      );
    }
  });

  test('catalog 组件名都能在对应子包的公开声明中找到', () {
    final packagesRoot = Directory('../../packages');
    if (!packagesRoot.existsSync()) return;

    for (final entry in catalog) {
      final packageName = entry.package.replaceFirst('w_tools_', '');
      final packageDir = Directory('${packagesRoot.path}/$packageName/lib');
      if (!packageDir.existsSync()) {
        fail('catalog 指向不存在的子包：${entry.package}');
      }

      final source = packageDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => file.readAsStringSync())
          .join('\n');

      for (final alias in entry.names) {
        final name = alias.replaceAll('*', '').trim();
        if (name.isEmpty) continue;
        final declaration = RegExp(
          r'\b(?:class|enum|mixin|typedef|extension)\s+' + RegExp.escape(name) + r'\b',
        );
        expect(
          declaration.hasMatch(source),
          isTrue,
          reason: 'catalog 引用了不存在的组件：$name（${entry.package}）',
        );
      }
    }
  });

  test('ASYNC-001：WAsyncTheme 的 builder 示例返回普通 Widget', () {
    final entry = findComponent('WAsyncTheme');
    expect(entry, isNotNull);
    expect(entry!.usage, isNotNull);
    expect(entry.usage, contains('loadingBuilder'));
    expect(entry.usage, isNot(contains('sliverLoadingBuilder')));
    expect(
      entry.usage,
      isNot(contains('SliverFillRemaining')),
      reason: 'sliver 复用普通 builder，由 WAsyncStateSliver 包 SliverFillRemaining',
    );
  });

  test('ASYNC-002：WCancelToken / WAsyncPagedSnapshot 各自可 explain', () {
    for (final name in <String>['WCancelToken', 'WAsyncPagedSnapshot']) {
      final entry = findComponent(name);
      expect(entry, isNotNull, reason: '$name 没有独立条目');
      expect(entry!.name, name, reason: '$name 仍被合并到 ${entry.name}');
      expect(entry.usage, isNotNull, reason: '$name 没有 usage');
    }
    expect(findComponent('WAsyncOptions'), isNull);
    expect(findComponent('WAsyncActivity'), isNull);
  });

  test('API-001：WApiSettings usage 不把 baseOptions 字段当方法调用', () {
    final entry = findComponent('WApiSettings');
    expect(entry, isNotNull);
    expect(entry!.usage, isNotNull);
    expect(entry.usage, contains('WApiSettings.baseOptions ='));
    expect(
      entry.usage,
      isNot(contains('WApiSettings.baseOptions(')),
      reason: 'baseOptions 是字段，不能像方法一样调用',
    );
  });

  test('API-012：WLogPart 可 explain 且带 usage', () {
    final entry = findComponent('WLogPart');
    expect(entry, isNotNull, reason: 'WLogPart 没有独立条目');
    expect(entry!.usage, isNotNull, reason: 'WLogPart 没有 usage');
    expect(entry.teach, isTrue, reason: 'WLogPart 是入口枚举，应 teach');
  });

  test('AUDIT-001~003：WMapOptions / WToastTheme / WMapItem 各自可 explain 且带 usage', () {
    for (final name in <String>['WMapOptions', 'WToastTheme', 'WMapItem']) {
      final entry = findComponent(name);
      expect(entry, isNotNull, reason: '$name 没有独立条目');
      expect(entry!.name, name, reason: '$name 仍被合并到 ${entry.name}');
      expect(entry.usage, isNotNull, reason: '$name 没有 usage');
      expect(entry.teach, isTrue, reason: '$name 是 entrypoints 核心入口，应 teach');
    }
  });

  test('AUDIT-004：WDebounce 可 explain 且带 usage / pitfalls', () {
    final entry = findComponent('WDebounce');
    expect(entry, isNotNull);
    expect(entry!.usage, isNotNull);
    expect(entry.pitfalls, isNotEmpty);
    expect(entry.teach, isTrue);
  });

  test('AUDIT-B1：WMap usage 不把 WMapZone 内联进 build', () {
    final entry = findComponent('WMap');
    expect(entry, isNotNull);
    expect(entry!.usage, isNotNull);
    expect(entry.usage, isNot(contains('WMap(zone: WMapZone')));
    expect(entry.usage, contains('final zone = WMapZone'));
    expect(entry.pitfalls.join(), contains('内联'));
  });

  test('AUDIT-B1：WAppPluginRunner 允许非 GetX 壳直接使用', () {
    final entry = findComponent('WAppPluginRunner');
    expect(entry, isNotNull);
    expect(entry!.dontUseFor, isNot(contains('不要绕过 WApp.init')));
    expect(entry.dontUseFor, contains('非 GetX'));
    expect(entry.pitfalls.join(), contains('firstFrame'));
  });

  test('AUDIT-B1：related 不自引用，pitfalls 不重复', () {
    final multi = findComponent('WFormMultiDropdown');
    expect(multi, isNotNull);
    expect(
      multi!.related.map((r) => r.replaceAll('`', '')),
      isNot(contains('WFormMultiDropdown')),
    );

    final paged = findComponent('WAsyncPagedList');
    expect(paged, isNotNull);
    expect(paged!.pitfalls.length, paged.pitfalls.toSet().length);
  });

  test('AUDIT-B1：WApiClient pitfall 指向 send + headers，而非 page 专属的 readTotalFromResponse', () {
    final entry = findComponent('WApiClient');
    expect(entry, isNotNull);
    final text = entry!.pitfalls.join('\n');
    expect(text, contains('send'));
    expect(text, contains('WApiResponse.headers'));
    expect(text, isNot(contains('readTotalFromResponse')));
  });
}
