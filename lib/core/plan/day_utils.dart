/// 日期串工具：统一 YYYY-MM-DD，并用 UTC 解析避免夏令时/时区误差。
String dayString(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseDay(String day) {
  final parts = day.split('-');
  return DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

String shiftDay(String day, int deltaDays) =>
    dayString(parseDay(day).add(Duration(days: deltaDays)));

int dayIndexSince(String firstDay, String day) =>
    parseDay(day).difference(parseDay(firstDay)).inDays + 1;
