import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:w_tools_cli/src/feedback/feedback_command.dart' as command;

void main() {
  test('CLI-018 feedback 命令层可在进程内调用（不再只存在于 bin）', () {
    final result = command.run(const <String>['--version']);
    expect(result.exitCode, 0);
  });

  test('本机没有 w_tools 台账时不搜索项目自己的 docs/feedback', () async {
    final root = Directory.systemTemp.createTempSync('wt_feedback_search_');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/fake_w_tools_cli').createSync();
    File('${root.path}/.dart_tool/package_config.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'w_tools_cli',
              'rootUri': '../fake_w_tools_cli',
              'packageUri': 'lib/',
            },
          ],
        }),
      );
    File('${root.path}/docs/feedback/ui.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('- 包/版本：w_tools_ui 1.0.0\n- 实际：needle\n');

    final out = <String>[];
    final code = await runZoned(
      () async => (await command.run(
        <String>['search', 'needle', '--root', root.path, '--json'],
      )).exitCode,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => out.add(line),
      ),
    );

    expect(code, 1, reason: '本机无台账时不应找到项目 docs/feedback 里的内容');
    expect(out.join('\n'), contains('"local":[]'));
  });
}
