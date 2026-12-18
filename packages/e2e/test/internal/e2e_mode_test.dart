import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_e2e/src/e2e_config.dart';

void main() {
  test('构建模式跳过原因优先级（覆盖 release / profile 分支）', () {
    E2eSkipReason? reason({
      bool debug = true,
      bool profile = false,
      bool release = false,
      bool envEnabled = true,
      bool profileEnabled = false,
    }) =>
        e2eModeSkipReason(
          debug: debug,
          profile: profile,
          release: release,
          envEnabled: envEnabled,
          profileEnabled: profileEnabled,
        );

    expect(reason(release: true, debug: false, envEnabled: true), E2eSkipReason.releaseBuild);
    expect(reason(envEnabled: false), E2eSkipReason.flagOff);
    expect(reason(debug: false, profile: true), E2eSkipReason.profileNotAllowed);
    expect(reason(debug: false, profile: true, profileEnabled: true), isNull);
    expect(reason(), isNull);
  });
}
