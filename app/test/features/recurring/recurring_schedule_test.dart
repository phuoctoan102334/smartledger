import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/recurring/domain/recurring_rule.dart';

void main() {
  group('FR-TXN-06 RecurringSchedule', () {
    test('monthly advances to same day next month', () {
      final next = RecurringSchedule.nextRun(
        from: DateTime.utc(2026, 1, 5, 8),
        frequency: RecurringFrequency.monthly,
      );
      expect(next, DateTime.utc(2026, 2, 5, 8));
    });

    test('monthly clamps to end of month', () {
      final next = RecurringSchedule.nextRun(
        from: DateTime.utc(2026, 1, 31, 8),
        frequency: RecurringFrequency.monthly,
      );
      expect(next, DateTime.utc(2026, 2, 28, 8));
    });

    test('weekly advances 7 days', () {
      final next = RecurringSchedule.nextRun(
        from: DateTime.utc(2026, 12, 13, 9),
        frequency: RecurringFrequency.weekly,
      );
      expect(next, DateTime.utc(2026, 12, 20, 9));
    });

    test('daily advances 1 day', () {
      final next = RecurringSchedule.nextRun(
        from: DateTime.utc(2026, 12, 13, 9),
        frequency: RecurringFrequency.daily,
      );
      expect(next, DateTime.utc(2026, 12, 14, 9));
    });

    test('dueOccurrences includes all missed runs up to now', () {
      final runs = RecurringSchedule.dueOccurrences(
        nextRunAt: DateTime.utc(2026, 1, 1, 8),
        now: DateTime.utc(2026, 1, 3, 8),
        frequency: RecurringFrequency.daily,
      );
      expect(runs, [
        DateTime.utc(2026, 1, 1, 8),
        DateTime.utc(2026, 1, 2, 8),
        DateTime.utc(2026, 1, 3, 8),
      ]);
    });

    test('dueOccurrences is empty when next run is in future', () {
      final runs = RecurringSchedule.dueOccurrences(
        nextRunAt: DateTime.utc(2026, 2, 1, 8),
        now: DateTime.utc(2026, 1, 15, 8),
        frequency: RecurringFrequency.monthly,
      );
      expect(runs, isEmpty);
    });
  });
}
