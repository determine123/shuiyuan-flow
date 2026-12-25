/// 相对时间：刚刚 / N 分钟前 / N 小时前 / N 天前 / M月D日 / YYYY年M月D日。
///
/// [now] 仅用于测试注入；传入空值或无法解析的时间返回空字符串，由调用方决定不渲染。
String formatRelativeTime(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  final local = time.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final diff = current.difference(local);
  // 未来时间（设备时钟偏差）按「刚刚」处理，不显示负数。
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  final monthDay = '${local.month}月${local.day}日';
  return local.year == current.year ? monthDay : '${local.year}年$monthDay';
}
