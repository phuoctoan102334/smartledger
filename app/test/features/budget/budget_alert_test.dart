import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/budget/domain/budget_alert.dart';

void main() {
  group('FR-BUD-02 budget alert', () {
    test('dưới 80% không cảnh báo', () {
      final alert = BudgetAlert.forSpent(spent: 79000, limit: 100000);
      expect(alert.level, BudgetAlertLevel.none);
      expect(alert.percent, 79);
      expect(alert.remaining, 21000);
    });

    test('đúng 80% là cảnh báo', () {
      final alert = BudgetAlert.forSpent(spent: 80000, limit: 100000);
      expect(alert.level, BudgetAlertLevel.warning);
      expect(alert.percent, 80);
    });

    test('99% vẫn là cảnh báo', () {
      expect(
        BudgetAlert.forSpent(spent: 99000, limit: 100000).level,
        BudgetAlertLevel.warning,
      );
    });

    test('đúng 100% là vượt ngân sách', () {
      final alert = BudgetAlert.forSpent(spent: 100000, limit: 100000);
      expect(alert.level, BudgetAlertLevel.exceeded);
      expect(alert.percent, 100);
      expect(alert.remaining, 0);
    });

    test('vượt 100% vẫn báo vượt, remaining kẹp 0', () {
      final alert = BudgetAlert.forSpent(spent: 120000, limit: 100000);
      expect(alert.level, BudgetAlertLevel.exceeded);
      expect(alert.percent, 120);
      expect(alert.remaining, 0);
    });

    test('spent âm coi như 0', () {
      final alert = BudgetAlert.forSpent(spent: -5000, limit: 100000);
      expect(alert.spent, 0);
      expect(alert.level, BudgetAlertLevel.none);
    });

    test('limit <= 0 là lỗi lập trình', () {
      expect(
        () => BudgetAlert.forSpent(spent: 1000, limit: 0),
        throwsArgumentError,
      );
      expect(
        () => BudgetAlert.forSpent(spent: 1000, limit: -1),
        throwsArgumentError,
      );
    });
  });
}
