import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/format.dart';

void main() {
  final now = DateTime(2026, 12, 25, 12, 0, 0);

  test('空时间不渲染', () {
    expect(formatRelativeTime(null, now: now), '');
  });

  test('一分钟内与未来时间（设备时钟偏差）都显示「刚刚」', () {
    expect(
      formatRelativeTime(now.subtract(const Duration(seconds: 30)), now: now),
      '刚刚',
    );
    expect(formatRelativeTime(now, now: now), '刚刚');
    expect(
      formatRelativeTime(now.add(const Duration(minutes: 5)), now: now),
      '刚刚',
    );
  });

  test('一小时内显示分钟，一天内显示小时，七天内显示天', () {
    expect(
      formatRelativeTime(now.subtract(const Duration(minutes: 1)), now: now),
      '1 分钟前',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(minutes: 59, seconds: 59)),
        now: now,
      ),
      '59 分钟前',
    );
    expect(
      formatRelativeTime(now.subtract(const Duration(hours: 1)), now: now),
      '1 小时前',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(hours: 23, minutes: 59)),
        now: now,
      ),
      '23 小时前',
    );
    expect(
      formatRelativeTime(now.subtract(const Duration(days: 1)), now: now),
      '1 天前',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(days: 6, hours: 23)),
        now: now,
      ),
      '6 天前',
    );
  });

  test('超过七天显示日期，跨年补全年份', () {
    expect(
      formatRelativeTime(now.subtract(const Duration(days: 7)), now: now),
      '12月18日',
    );
    expect(formatRelativeTime(DateTime(2026, 1, 3, 8, 30), now: now), '1月3日');
    expect(formatRelativeTime(DateTime(2025, 12, 20), now: now), '2025年12月20日');
  });

  test('UTC 时间按本地时区换算后参与日期展示', () {
    final utc = DateTime.utc(2025, 12, 20, 0, 0);
    final local = utc.toLocal();
    expect(
      formatRelativeTime(utc, now: now),
      '${local.year}年${local.month}月${local.day}日',
    );
  });
}
