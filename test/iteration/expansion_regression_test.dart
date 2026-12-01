// ignore_for_file: avoid_redundant_argument_values

import 'package:rrule/rrule.dart';
import 'package:test/test.dart';

/// [start] から [step] ずつ進めた日時のうち [where] に当たるものを先頭から
/// [count] 個返す。期待値を展開処理とは別の素朴な方法で作るために使う。
List<DateTime> _bruteForce(
  DateTime start,
  Duration step, {
  required bool Function(DateTime) where,
  required int count,
}) {
  final result = <DateTime>[];
  for (var current = start;
      result.length < count;
      current = current.add(step)) {
    if (where(current)) result.add(current);
  }
  return result;
}

List<DateTime> _instances(String rrule, DateTime start, {int take = 10}) {
  return RecurrenceRule.fromString(rrule)
      .getInstances(start: start)
      .take(take)
      .toList();
}

void main() {
  group('SECONDLY', () {
    test('advances by the interval', () {
      expect(
        _instances(
          'RRULE:FREQ=SECONDLY;COUNT=5;INTERVAL=15',
          DateTime.utc(2025, 1, 1, 9),
        ),
        [
          DateTime.utc(2025, 1, 1, 9, 0, 0),
          DateTime.utc(2025, 1, 1, 9, 0, 15),
          DateTime.utc(2025, 1, 1, 9, 0, 30),
          DateTime.utc(2025, 1, 1, 9, 0, 45),
          DateTime.utc(2025, 1, 1, 9, 1, 0),
        ],
      );
    });

    test('advances by an interval of more than a minute', () {
      expect(
        _instances(
          'RRULE:FREQ=SECONDLY;COUNT=3;INTERVAL=90',
          DateTime.utc(2025, 1, 1, 9),
        ),
        [
          DateTime.utc(2025, 1, 1, 9, 0, 0),
          DateTime.utc(2025, 1, 1, 9, 1, 30),
          DateTime.utc(2025, 1, 1, 9, 3, 0),
        ],
      );
    });

    test('applies BYMINUTE to the time after adding the whole interval', () {
      final start = DateTime.utc(2025, 1, 1, 0, 1);
      expect(
        _instances(
          'RRULE:FREQ=SECONDLY;INTERVAL=90;BYMINUTE=1',
          start,
          take: 8,
        ),
        _bruteForce(
          start,
          const Duration(seconds: 90),
          where: (it) => it.minute == 1,
          count: 8,
        ),
      );
    });
  });

  group('MINUTELY', () {
    test('applies BYHOUR to the time after adding the whole interval', () {
      final start = DateTime.utc(2025, 1, 1, 1);
      expect(
        _instances('RRULE:FREQ=MINUTELY;INTERVAL=75;BYHOUR=1', start, take: 8),
        _bruteForce(
          start,
          const Duration(minutes: 75),
          where: (it) => it.hour == 1,
          count: 8,
        ),
      );
    });

    test('INTERVAL=90 with BYHOUR=0 occurs at midnight every day', () {
      expect(
        _instances(
          'RRULE:FREQ=MINUTELY;INTERVAL=90;BYHOUR=0',
          DateTime.utc(2025, 1, 1),
          take: 3,
        ),
        [
          DateTime.utc(2025, 1, 1),
          DateTime.utc(2025, 1, 2),
          DateTime.utc(2025, 1, 3),
        ],
      );
    });
  });

  group('unreachable BYHOUR / BYMINUTE / BYSECOND end the expansion', () {
    for (final rrule in [
      'RRULE:FREQ=HOURLY;INTERVAL=2;BYHOUR=9',
      'RRULE:FREQ=HOURLY;UNTIL=20250201T000000;INTERVAL=2;BYHOUR=9',
      'RRULE:FREQ=MINUTELY;INTERVAL=2;BYMINUTE=1',
      'RRULE:FREQ=MINUTELY;INTERVAL=120;BYHOUR=9',
      'RRULE:FREQ=SECONDLY;INTERVAL=2;BYSECOND=1',
      'RRULE:FREQ=SECONDLY;INTERVAL=7200;BYHOUR=9',
    ]) {
      test(rrule, () {
        // 10:00:00 から間隔ずつ進めても BY の値には一度も届かない。
        expect(_instances(rrule, DateTime.utc(2025, 1, 1, 10)), isEmpty);
      });
    }
  });

  test('HOURLY skips the days filtered out by BYDAY', () {
    // 2025-01-05 は日曜日。
    expect(
      _instances(
        'RRULE:FREQ=HOURLY;INTERVAL=5;BYDAY=MO',
        DateTime.utc(2025, 1, 5, 22),
        take: 6,
      ),
      [
        DateTime.utc(2025, 1, 6, 3),
        DateTime.utc(2025, 1, 6, 8),
        DateTime.utc(2025, 1, 6, 13),
        DateTime.utc(2025, 1, 6, 18),
        DateTime.utc(2025, 1, 6, 23),
        DateTime.utc(2025, 1, 13, 0),
      ],
    );
  });

  test('a negative BYWEEKNO counts the last week as -1', () {
    // ISO 週で 2025 年は 52 週、2026 年は 53 週、2027 年は 52 週ある。
    expect(
      _instances(
        'RRULE:FREQ=YEARLY;COUNT=3;BYDAY=MO;BYWEEKNO=-1',
        DateTime.utc(2025, 1, 1),
      ),
      [
        DateTime.utc(2025, 12, 22),
        DateTime.utc(2026, 12, 28),
        DateTime.utc(2027, 12, 27),
      ],
    );
    // 2026 年の第 1 週(2025-12-29 始まり)は 53 週ある年の -53 週。
    expect(
      _instances(
        'RRULE:FREQ=YEARLY;COUNT=1;BYDAY=MO;BYWEEKNO=-53',
        DateTime.utc(2025, 1, 1),
      ),
      [DateTime.utc(2025, 12, 29)],
    );
  });

  group('rules that never occur end quickly', () {
    for (final frequency in [
      'YEARLY',
      'MONTHLY',
      // WEEKLY では BYMONTHDAY を使えない。
      'DAILY',
      'HOURLY',
      'MINUTELY',
      'SECONDLY',
    ]) {
      final rrule = 'RRULE:FREQ=$frequency;BYMONTHDAY=30;BYMONTH=2';
      test(
        rrule,
        () => expect(_instances(rrule, DateTime.utc(2025, 1, 1)), isEmpty),
        timeout: const Timeout(Duration(seconds: 10)),
      );
    }
  });

  group('rare rules are not cut off', () {
    test('February 29 skips 2100', () {
      expect(
        _instances(
          'RRULE:FREQ=DAILY;COUNT=2;BYMONTHDAY=29;BYMONTH=2',
          DateTime.utc(2097, 3, 1),
        ),
        [DateTime.utc(2104, 2, 29), DateTime.utc(2108, 2, 29)],
      );
    });

    test('a yearly interval that does not divide 400', () {
      // 2000 年から 300 年おきだと、2 月 29 日があるのは 2000 年と 3200 年。
      expect(
        _instances(
          'RRULE:FREQ=YEARLY;COUNT=2;INTERVAL=300;BYMONTHDAY=29;BYMONTH=2',
          DateTime.utc(2000, 2, 29),
        ),
        [DateTime.utc(2000, 2, 29), DateTime.utc(3200, 2, 29)],
      );
    });
  });
}
