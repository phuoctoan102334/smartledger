import 'package:smartledger/core/result.dart';

import 'recurring_rule.dart';

abstract interface class RecurringRepository {
  Future<Result<RecurringRule>> create(RecurringRuleInput input);
  Future<Result<List<RecurringRule>>> list({bool activeOnly = false});
  Future<Result<RecurringRule>> setActive(String id, bool active);
  Future<Result<void>> delete(String id);

  /// Tạo các giao dịch đến hạn (FR-TXN-06). Trả về số giao dịch đã tạo.
  /// Idempotent theo [nextRunAt]: mỗi lần tạo sẽ đẩy nextRunAt về tương lai.
  Future<Result<int>> applyDue();
}
