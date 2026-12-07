import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_core/w_tools_core.dart';

void main() {
  test('未初始化读取抛 StateError，不把未初始化当没有数据', () {
    expect(WStorage.isInitialized, isFalse);
    expect(() => WStorage.getString('k'), throwsStateError);
    expect(() => WStorage.prefs, throwsStateError);
  });
}
