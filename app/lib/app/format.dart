/// "5 h 20 min", "12 min", "< 1 min".
String formatDuration(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '< 1 min';
  if (m < 60) return '$m min';
  final h = m ~/ 60, rest = m % 60;
  return rest == 0 ? '$h h' : '$h h $rest min';
}

String formatPercent(double f) => '${(f * 100).clamp(0, 100).floor()}%';

String formatSpeed(double s) {
  final t = s.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  return '$t×';
}
