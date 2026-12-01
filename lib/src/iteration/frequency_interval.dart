import 'package:time/time.dart';

import '../frequency.dart';
import '../recurrence_rule.dart';
import '../utils.dart';

/// [currentStart] の次の期間の開始を返す。
///
/// 1 日より細かい頻度で、間隔ずつ進めて届く時刻が `BYHOUR` / `BYMINUTE` /
/// `BYSECOND` に一度も当たらないときは、以後の期間に発生がないので `null` を返す。
DateTime? addFrequencyAndInterval(
  RecurrenceRule rrule,
  DateTime currentStart, {
  required bool wereDatesFiltered,
}) {
  assert(currentStart.isValidRruleDateTime);

  if (rrule.frequency == Frequency.yearly) {
    return currentStart._addYears(rrule.actualInterval);
  } else if (rrule.frequency == Frequency.monthly) {
    return currentStart._addMonths(rrule.actualInterval);
  } else if (rrule.frequency == Frequency.weekly) {
    return currentStart._addWeeks(rrule.actualInterval, rrule.actualWeekStart);
  } else if (rrule.frequency == Frequency.daily) {
    return currentStart._addDays(rrule.actualInterval);
  } else if (rrule.frequency == Frequency.hourly) {
    return currentStart._addSubDaily(
      stepSeconds: rrule.actualInterval * Duration.secondsPerHour,
      wereDatesFiltered: wereDatesFiltered,
      byHours: rrule.byHours,
    );
  } else if (rrule.frequency == Frequency.minutely) {
    return currentStart._addSubDaily(
      stepSeconds: rrule.actualInterval * Duration.secondsPerMinute,
      wereDatesFiltered: wereDatesFiltered,
      byHours: rrule.byHours,
      byMinutes: rrule.byMinutes,
    );
  } else if (rrule.frequency == Frequency.secondly) {
    return currentStart._addSubDaily(
      stepSeconds: rrule.actualInterval,
      wereDatesFiltered: wereDatesFiltered,
      byHours: rrule.byHours,
      byMinutes: rrule.byMinutes,
      bySeconds: rrule.bySeconds,
    );
  }

  throw ArgumentError('Unknown frequency: ${rrule.frequency}.');
}

extension _FrequencyIntervalCalculation on DateTime {
  DateTime _addYears(int years) => plusYears(years);

  DateTime _addMonths(int months) => plusMonths(months);

  DateTime _addWeeks(int weeks, int weekStart) {
    final surplusDays = (weekday - weekStart) % DateTime.daysPerWeek;
    return add(weeks.weeks).subtract(surplusDays.days);
  }

  DateTime _addDays(int days) => add(days.days);

  /// HOURLY / MINUTELY / SECONDLY の次の期間の開始を返す。
  ///
  /// [stepSeconds] は間隔全体を秒にした値。間隔全体を足した後の日時で
  /// [byHours] / [byMinutes] / [bySeconds] を判定する(空なら判定しない)。
  ///
  /// 時刻(1 日の中の秒)は `stepSeconds` を足すたびに
  /// `secondsPerDay / gcd(stepSeconds, secondsPerDay)` 回で一巡するので、
  /// それだけ試して当たらなければ以後も当たらないとみなして `null` を返す。
  DateTime? _addSubDaily({
    required int stepSeconds,
    required bool wereDatesFiltered,
    List<int> byHours = const [],
    List<int> byMinutes = const [],
    List<int> bySeconds = const [],
  }) {
    assert(stepSeconds > 0);

    final secondOfDay = hour * Duration.secondsPerHour +
        minute * Duration.secondsPerMinute +
        second;
    var offset = 0;
    if (wereDatesFiltered) {
      // この日は日付で除かれたので、この日の最後の繰り返しまで飛ばす。
      final secondsToLastSecondOfDay = Duration.secondsPerDay - 1 - secondOfDay;
      offset = secondsToLastSecondOfDay ~/ stepSeconds * stepSeconds;
    }

    final stepsPerCycle =
        Duration.secondsPerDay ~/ stepSeconds.gcd(Duration.secondsPerDay);
    for (var i = 0; i < stepsPerCycle; i++) {
      offset += stepSeconds;
      final candidate = (secondOfDay + offset) % Duration.secondsPerDay;
      final candidateHour = candidate ~/ Duration.secondsPerHour;
      final candidateMinute =
          candidate % Duration.secondsPerHour ~/ Duration.secondsPerMinute;
      final candidateSecond = candidate % Duration.secondsPerMinute;
      if (byHours.isEmptyOrContains(candidateHour) &&
          byMinutes.isEmptyOrContains(candidateMinute) &&
          bySeconds.isEmptyOrContains(candidateSecond)) {
        return add(Duration(seconds: offset));
      }
    }
    return null;
  }
}
