import '../by_week_day_entry.dart';
import '../codecs/string/ical.dart';
import '../frequency.dart';
import '../recurrence_rule.dart';
import '../utils.dart';
import 'date_set.dart';
import 'date_set_filtering.dart';
import 'frequency_interval.dart';
import 'set_positions_list.dart';
import 'time_set.dart';

/// The actual calculation of recurring instances of [rrule].
///
/// Inspired by https://github.com/jakubroztocil/rrule/blob/df660bf5973cf4ec993738c2cca0f4cec1f9c6e6/src/iter/index.ts.
Iterable<DateTime> getRecurrenceRuleInstances(
  RecurrenceRule rrule, {
  required DateTime start,
  DateTime? after,
  bool includeAfter = false,
  DateTime? before,
  bool includeBefore = false,
}) sync* {
  assert(start.isValidRruleDateTime);
  assert(after.isValidRruleDateTime);
  assert(before.isValidRruleDateTime);
  if (after != null) assert(after >= start);
  if (before != null) assert(before >= start);

  rrule = _prepare(rrule, start);

  var count = rrule.count;

  var currentStart = start;
  if (rrule.actualInterval == 1 &&
      count == null &&
      after != null &&
      rrule.frequency <= Frequency.daily) {
    // Shortcut for not calculating unnecessary recurrences.
    currentStart = after;
  }

  var timeSet = makeTimeSet(rrule, start.timeOfDay);

  // 候補が 1 つも出ないまま、この長さを超えて進んだら、以後も出ないので止める。
  final maxGapWithoutCandidates = _maxGapWithoutCandidates(rrule);
  var lastPeriodWithCandidates = currentStart;

  while (true) {
    final dateSet = makeDateSet(rrule, currentStart.atStartOfDay);
    final isFiltered = removeFilteredDates(rrule, dateSet);

    Iterable<DateTime> results;
    if (rrule.hasBySetPositions) {
      results = buildSetPositionsList(rrule, dateSet, timeSet)
          .where((dt) => start <= dt);
    } else {
      results = dateSet.includedDates.expand((date) {
        return timeSet.map((time) => date.add(time));
      });
    }

    for (final result in results) {
      if (rrule.until != null && result > rrule.until!) return;
      if (before != null) {
        if (!includeBefore && result >= before) return;
        if (includeBefore && result > before) return;
      }

      if (result < start) continue;
      lastPeriodWithCandidates = currentStart;

      var isInRange = true;
      if (after != null) {
        if (!includeAfter && result <= after) isInRange = false;
        if (includeAfter && result < after) isInRange = false;
      }

      if (isInRange) yield result;

      if (count != null) {
        count--;
        if (count <= 0) return;
      }
    }

    final nextStart = addFrequencyAndInterval(
      rrule,
      currentStart,
      wereDatesFiltered: isFiltered,
    );
    if (nextStart == null) return;
    currentStart = nextStart;
    if (currentStart.year > iCalMaxYear) return;
    if (maxGapWithoutCandidates != null &&
        currentStart.difference(lastPeriodWithCandidates) >
            maxGapWithoutCandidates) {
      return;
    }

    if (rrule.frequency > Frequency.daily) {
      timeSet = createTimeSet(rrule, currentStart.timeOfDay);
    }
  }
}

/// グレゴリオ暦は 400 年(146097 日 = 20871 週)で、日付・曜日・週番号の並びが
/// 元に戻る。
const _yearsPerGregorianCycle = 400;
const _daysPerGregorianCycle = 146097;

/// 候補のない期間がこれより長く続いたら、以後も候補が出ないと言える長さ。
///
/// 各期間の開始は、頻度の単位で見ると `start` から間隔ずつ進む等差数列になる
/// (HOURLY などで日付が除かれて飛ばす分も間隔の倍数)。期間の中の候補は、その
/// 期間が 400 年周期のどこにあるかだけで決まる。等差数列が 400 年周期の同じ
/// 位置に戻るのは `interval / gcd(interval, 400 年の単位数)` 周期後なので、
/// 候補のある期間の次の候補は、その長さ以内に必ず現れる。
///
/// その長さが [iCalMaxYear] を超えるときは `null`(上限を設けない)を返す。
Duration? _maxGapWithoutCandidates(RecurrenceRule rrule) {
  final unitsPerCycle = switch (rrule.frequency) {
    Frequency.yearly => _yearsPerGregorianCycle,
    Frequency.monthly => _yearsPerGregorianCycle * DateTime.monthsPerYear,
    Frequency.weekly => _daysPerGregorianCycle ~/ DateTime.daysPerWeek,
    Frequency.daily => _daysPerGregorianCycle,
    Frequency.hourly => _daysPerGregorianCycle * Duration.hoursPerDay,
    Frequency.minutely => _daysPerGregorianCycle * Duration.minutesPerDay,
    Frequency.secondly => _daysPerGregorianCycle * Duration.secondsPerDay,
    _ => throw ArgumentError('Unknown frequency: ${rrule.frequency}.'),
  };
  final interval = rrule.actualInterval;
  final cycles = interval ~/ interval.gcd(unitsPerCycle);
  if (cycles * _yearsPerGregorianCycle > iCalMaxYear) return null;
  return Duration(days: cycles * _daysPerGregorianCycle);
}

RecurrenceRule _prepare(RecurrenceRule rrule, DateTime start) {
  assert(start.isValidRruleDateTime);

  final byDatesEmpty = rrule.byWeekDays.isEmpty &&
      rrule.byMonthDays.isEmpty &&
      rrule.byYearDays.isEmpty &&
      rrule.byWeeks.isEmpty;

  return RecurrenceRule(
    frequency: rrule.frequency,
    until: rrule.until,
    count: rrule.count,
    interval: rrule.interval,
    bySeconds: rrule.bySeconds.isEmpty && rrule.frequency < Frequency.secondly
        ? [start.second]
        : rrule.bySeconds,
    byMinutes: rrule.byMinutes.isEmpty && rrule.frequency < Frequency.minutely
        ? [start.minute]
        : rrule.byMinutes,
    byHours: rrule.byHours.isEmpty && rrule.frequency < Frequency.hourly
        ? [start.hour]
        : rrule.byHours,
    byWeekDays: byDatesEmpty && rrule.frequency == Frequency.weekly
        ? [ByWeekDayEntry(start.weekday)]
        : rrule.byWeekDays,
    byMonthDays: byDatesEmpty &&
            (rrule.frequency == Frequency.monthly ||
                rrule.frequency == Frequency.yearly)
        ? [start.day]
        : rrule.byMonthDays,
    byYearDays: rrule.byYearDays,
    byWeeks: rrule.byWeeks,
    byMonths: byDatesEmpty &&
            rrule.frequency == Frequency.yearly &&
            rrule.byMonths.isEmpty
        ? [start.month]
        : rrule.byMonths,
    bySetPositions: rrule.bySetPositions,
    weekStart: rrule.weekStart,
  );
}
