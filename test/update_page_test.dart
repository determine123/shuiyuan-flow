import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/update_page.dart';

void main() {
  test('版本按数字比较，同版本正式版优先且拒绝降级', () {
    expect(newerFlowVersion('v0.3.5', '0.3.5-preview.2'), isTrue);
    expect(newerFlowVersion('v0.3.5-preview.10', '0.3.5-preview.2'), isTrue);
    expect(newerFlowVersion('v0.3.5-preview.1', '0.3.5'), isFalse);
    expect(newerFlowVersion('v0.3.4', '0.3.5-preview.1'), isFalse);
    expect(newerFlowVersion('v1.0.0/other', flowVersion), isFalse);
    expect(newerFlowVersion(flowVersion, flowVersion), isFalse);
  });
}
