/// Hours as the app writes them everywhere: minutes under one hour, one
/// decimal otherwise ("45m", "3.2h").
String formatHours(double hours) =>
    hours < 1 ? '${(hours * 60).round()}m' : '${hours.toStringAsFixed(1)}h';

/// A whole number with thousands separators ("48,214").
String formatCount(num value) {
  final digits = value.round().abs().toString();
  final buf = StringBuffer(value.round() < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// Percent of [target] reached by [played], clamped to 0-100, as text.
String progressPercentText(double played, double target) =>
    '${((played / target) * 100).clamp(0.0, 100.0).toStringAsFixed(0)}%';

/// Reads a number typed by the user; a comma works as the decimal mark
/// ("1,5" is 1.5). Null when it is not a number.
double? parseDecimal(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));
