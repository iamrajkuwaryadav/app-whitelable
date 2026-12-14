import '../config/app_config.dart';

/// Small formatter driven by the client's market config, so no intl package
/// or per-client code is needed. Supports Indian (12,34,567) and Western
/// (1,234,567) digit grouping.
class Fmt {
  Fmt(this.market);
  final MarketConfig market;

  String money(double v, {int decimals = 2, bool sign = false}) {
    final s = number(v.abs(), decimals: decimals);
    final prefix = v < 0 ? '-' : (sign && v > 0 ? '+' : '');
    return '$prefix${market.currencySymbol}$s';
  }

  String number(double v, {int decimals = 2}) {
    final fixed = v.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final grouped = _group(parts[0]);
    return parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
  }

  String qty(double v, String unit) {
    final d = v == v.roundToDouble() ? 0 : (v * 10 == (v * 10).roundToDouble() ? 1 : 3);
    return '${number(v, decimals: d)} $unit';
  }

  String pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(2)}%';

  String _group(String digits) {
    if (digits.length <= 3) return digits;
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final size = market.indianGrouping ? 2 : 3;
    final chunks = <String>[];
    while (rest.length > size) {
      chunks.insert(0, rest.substring(rest.length - size));
      rest = rest.substring(0, rest.length - size);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    return '${chunks.join(',')},$last3';
  }
}

String fmtDate(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
}

String fmtTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}
