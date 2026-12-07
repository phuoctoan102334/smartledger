import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/budget/data/budget_repository_impl.dart';
import 'package:smartledger/features/budget/domain/budget.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late FakeClock clock;
  late BudgetRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 4, 10));
    repo = BudgetRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  test('FR-BUD-01 tạo ngân sách tổng theo tháng (categoryId null)', () async {
    final created = unwrap(
      await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: 5000000),
      ),
    );

    expect(created.id, isNotEmpty);
    expect(created.month, '2026-12');
    expect(created.limitAmount, 5000000);
    expect(created.categoryId, isNull);
    expect(created.alertThresholds, isNull);
    expect(created.createdAt, clock.now().toUtc());
    expect(created.updatedAt, clock.now().toUtc());
    expect(created.deletedAt, isNull);
  });

  test('FR-BUD-01 tạo ngân sách theo danh mục với ngưỡng cảnh báo', () async {
    final created = unwrap(
      await repo.create(
        const BudgetInput(
          month: '2026-12',
          limitAmount: 1500000,
          categoryId: 'cat-an-uong',
          alertThresholds: '[80,100]',
        ),
      ),
    );

    expect(created.categoryId, 'cat-an-uong');
    expect(created.alertThresholds, '[80,100]');
    expect(unwrap(await repo.byId(created.id))!.categoryId, 'cat-an-uong');
  });

  test(
    'FR-BUD-01 từ chối tháng sai định dạng / hạn mức <= 0 (validation)',
    () async {
      final badMonth = await repo.create(
        const BudgetInput(month: '12/2026', limitAmount: 100000),
      );
      final badMonthNumber = await repo.create(
        const BudgetInput(month: '2026-13', limitAmount: 100000),
      );
      final zeroLimit = await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: 0),
      );
      final negativeLimit = await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: -1),
      );

      for (final res in [badMonth, badMonthNumber, zeroLimit, negativeLimit]) {
        final failure = unwrapFailure(res);
        expect(failure.code, FailureCode.validation);
        expect(failure.message, isNotNull);
      }
      // Dữ liệu sai không được ghi vào DB.
      expect(unwrap(await repo.list()), isEmpty);
    },
  );

  test('FR-BUD-01 byId trả null khi không có bản ghi', () async {
    expect(unwrap(await repo.byId('khong-co')), isNull);
  });

  test('FR-BUD-01 list bỏ qua bản ghi xoá mềm (BR-06)', () async {
    final overall = unwrap(
      await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: 5000000),
      ),
    );
    final category = unwrap(
      await repo.create(
        const BudgetInput(
          month: '2026-12',
          limitAmount: 1500000,
          categoryId: 'cat-an-uong',
        ),
      ),
    );

    expect(unwrap(await repo.list()).map((b) => b.id).toSet(), {
      overall.id,
      category.id,
    });

    expect(await repo.softDelete(category.id), isA<Success<void>>());
    final active = unwrap(await repo.list());
    expect(active.map((b) => b.id), [overall.id]);
    expect(unwrap(await repo.list(includeArchived: true)).length, 2);
    expect(unwrap(await repo.byId(category.id)), isNull);
  });

  test('FR-BUD-01 update đổi hạn mức/tháng, giữ createdAt (BR-02)', () async {
    final created = unwrap(
      await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: 5000000),
      ),
    );
    clock.advance(const Duration(days: 1));

    final updated = unwrap(
      await repo.update(
        created.id,
        const BudgetInput(
          month: '2027-01',
          limitAmount: 6000000,
          categoryId: 'cat-di-lai',
        ),
      ),
    );

    expect(updated.id, created.id);
    expect(updated.month, '2027-01');
    expect(updated.limitAmount, 6000000);
    expect(updated.categoryId, 'cat-di-lai');
    expect(updated.createdAt, created.createdAt);
    expect(updated.updatedAt, clock.now().toUtc());

    final badUpdate = await repo.update(
      created.id,
      const BudgetInput(month: '2027-01', limitAmount: 0),
    );
    expect(unwrapFailure(badUpdate).code, FailureCode.validation);
    expect(
      unwrapFailure(
        await repo.update(
          'khong-co',
          const BudgetInput(month: '2027-01', limitAmount: 1000),
        ),
      ).code,
      FailureCode.notFound,
    );
  });

  test('FR-BUD-01 softDelete đặt deleted_at/updated_at (BR-06)', () async {
    final created = unwrap(
      await repo.create(
        const BudgetInput(month: '2026-12', limitAmount: 5000000),
      ),
    );
    clock.advance(const Duration(hours: 3));

    expect(await repo.softDelete(created.id), isA<Success<void>>());
    final archived = unwrap(await repo.list(includeArchived: true)).single;
    expect(archived.deletedAt, clock.now().toUtc());
    expect(archived.updatedAt, clock.now().toUtc());
    expect(
      unwrapFailure(await repo.softDelete(created.id)).code,
      FailureCode.notFound,
    );
  });

  test(
    'FR-BUD-01 lỗi CSDL được gói Failure(db), không exception thoát ra',
    () async {
      // Lỗi hạ tầng thật (bảng biến mất) phải dừng ở ranh giới repository.
      await db.customStatement('DROP TABLE budgets');

      final res = await repo.list();
      expect(unwrapFailure(res).code, FailureCode.db);
    },
  );
}
