const _kMonthAbbr = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Returns the 3-letter month abbreviation for [month] (1 = January, 12 = December).
String monthAbbr(int month) => _kMonthAbbr[month - 1];

/// The day a game is finished if [budgetPerDay] hours go to it every day:
/// "Jan 5", or "Jan 5, 2027" across a year boundary. Null when
/// [hoursRemaining] ≤ 0 or [budgetPerDay] ≤ 0. Counts calendar days, so a
/// daylight-saving change cannot move it by one.
String? doneByDate(double hoursRemaining, double budgetPerDay,
    {DateTime? now}) {
  if (hoursRemaining <= 0 || budgetPerDay <= 0) return null;
  final days = (hoursRemaining / budgetPerDay).ceil();
  final today = now ?? DateTime.now();
  final date = DateTime(today.year, today.month, today.day + days);
  final yearSuffix = date.year == today.year ? '' : ', ${date.year}';
  return '${monthAbbr(date.month)} ${date.day}$yearSuffix';
}

/// "Est. done by Jan 5", or null when there is nothing to estimate.
String? estimatedDoneByLabel(double hoursRemaining, double budgetPerDay,
    {DateTime? now}) {
  final date = doneByDate(hoursRemaining, budgetPerDay, now: now);
  return date == null ? null : 'Est. done by $date';
}
