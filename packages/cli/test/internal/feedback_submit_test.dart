import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:w_tools_cli/src/feedback/feedback_submit.dart';

const _body = '''- 包/版本：w_tools_ui 5.0.0
- 环境：Flutter 3.44 / macOS
- 命令 / 输入：WImage(...)
- 期望：显示图片
- 实际：空白
- 影响：页面不可用
- 建议：补错误提示
- 复现数据：见附件
''';

void main() {
  test('缺少必填字段时列出字段', () {
    final draft = FeedbackDraft(package: 'ui', title: '空白', body: '- 包/版本：w_tools_ui 5.0.0');
    expect(draft.missingFields, isNotEmpty);
    expect(draft.missingFields, contains('环境'));
  });

  test('必填字段留空（模板原样提交）也算缺失', () {
    final draft = FeedbackDraft(
      package: 'ui',
      title: '空白',
      body: '''- 包/版本：w_tools_ui 5.0.0
- 环境：
- 命令 / 输入：x
- 期望：x
- 实际：x
- 影响：x
- 建议：x
- 复现数据：x
''',
    );
    expect(draft.missingFields, contains('环境'));
  });

  test('合法正文补待处理标题并生成预填 URL', () {
    final draft = FeedbackDraft(package: 'ui', title: 'WImage 空白', body: _body);
    expect(draft.missingFields, isEmpty);
    expect(draft.body, startsWith('### [待处理] ui: WImage 空白'));
    expect(draft.body, contains('- 状态变更：'));
    expect(draft.issueTitle, '[feedback][ui] WImage 空白');
    expect(draft.issueUrl.host, 'github.com');
    expect(draft.issueUrl.queryParameters['title'], draft.issueTitle);
    expect(draft.issueUrl.queryParameters['body'], contains('w_tools_ui 5.0.0'));
  });

  test('--repo 同时影响 issueUrl 与 ghCommand', () {
    final draft = FeedbackDraft(
      package: 'ui',
      title: 'WImage 空白',
      body: _body,
      repo: 'fork/w_tools',
    );
    expect(draft.issueUrl.path, '/fork/w_tools/issues/new');
    expect(draft.ghCommand, contains('--repo fork/w_tools'));
    expect(draft.toJson()['url'], contains('/fork/w_tools/issues/new'));
  });

  test('Issue 正文去掉台账元数据，台账正文仍保留', () {
    final draft = FeedbackDraft(package: 'ui', title: 'WImage 空白', body: _body);

    expect(draft.body, startsWith('### [待处理] ui: WImage 空白'));
    expect(draft.body, contains('- 状态变更：'));

    expect(draft.issueBody, isNot(contains('### [待处理]')));
    expect(draft.issueBody, isNot(contains('状态变更')));
    expect(draft.issueBody, startsWith('- 包/版本：w_tools_ui 5.0.0'));
    expect(draft.issueBody, contains('- 复现数据：见附件'));
    expect(draft.issueUrl.queryParameters['body'], draft.issueBody);
  });

  test('searchLocal 可按解析后的台账目录查重（消费方台账不在项目根）', () {
    final root = Directory.systemTemp.createTempSync('wt_fb_search_dir_');
    addTearDown(() => root.deleteSync(recursive: true));
    final ledger = Directory(p.join(root.path, 'repo', 'docs', 'feedback'))
      ..createSync(recursive: true);
    File(p.join(ledger.path, 'ui.md')).writeAsStringSync('### WImage 空白\n');
    final projectRoot = Directory(p.join(root.path, 'app'))..createSync(recursive: true);

    expect(searchLocal(projectRoot, query: 'WImage'), isEmpty);
    final hits = searchLocal(
      projectRoot,
      query: 'WImage',
      ledgerDir: ledger.path,
    );
    expect(hits.single.file, p.join(ledger.path, 'ui.md'));
  });

  test('searchLocal 搜台账并按包过滤', () {
    final root = Directory.systemTemp.createTempSync('wt_fb_search_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dir = Directory(p.join(root.path, 'docs', 'feedback'))..createSync(recursive: true);
    File(p.join(dir.path, 'ui.md')).writeAsStringSync('### WImage 空白\n');
    File(p.join(dir.path, 'api.md')).writeAsStringSync('### WImage 404\n');

    final hits = searchLocal(root, query: 'WImage');
    expect(hits.length, 2);

    final filtered = searchLocal(root, package: 'ui', query: 'WImage');
    expect(filtered.single.file, endsWith('ui.md'));
  });
}
