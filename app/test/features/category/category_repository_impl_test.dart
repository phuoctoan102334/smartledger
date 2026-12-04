import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/domain/category.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late CategoryRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    repo = CategoryRepositoryImpl(
      db,
      clock: FakeClock(DateTime.utc(2026, 12, 4, 10)),
    );
  });

  tearDown(() => db.close());

  test('FR-CAT-01 seed đủ 11 danh mục mặc định', () async {
    final cats = unwrap(await repo.list());
    expect(cats.length, 11);
    expect(cats.every((c) => c.isDefault), isTrue);
    expect(cats.map((c) => c.name), containsAll(['Ăn uống', 'Thu nhập']));
    expect(cats.map((c) => c.sortOrder).toList(), [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
    ]);
    final thuNhap = cats.firstWhere((c) => c.name == 'Thu nhập');
    expect(thuNhap.kind, CategoryKind.income);
    expect(cats.where((c) => c.kind == CategoryKind.expense).length, 10);
  });

  test('tạo danh mục tuỳ chỉnh và ẩn/hiện (FR-CAT-01)', () async {
    final custom = unwrap(
      await repo.create(
        const CategoryInput(name: 'Thú cưng', kind: CategoryKind.expense),
      ),
    );
    expect(unwrap(await repo.list()).length, 12);

    expect(await repo.setHidden(custom.id, true), isA<Success<void>>());
    expect(unwrap(await repo.list()).length, 11);
    expect(unwrap(await repo.list(includeHidden: true)).length, 12);

    expect(await repo.setHidden(custom.id, false), isA<Success<void>>());
    expect(unwrap(await repo.list()).length, 12);
  });

  test('danh mục mặc định chỉ ẩn được, không sửa/không xoá', () async {
    final cats = unwrap(await repo.list());
    final target = cats.firstWhere((c) => c.name == 'Ăn uống');

    final updateRes = await repo.update(
      target.id,
      const CategoryInput(name: 'Ăn uống gì đó', kind: CategoryKind.expense),
    );
    expect(unwrapFailure(updateRes).code, FailureCode.validation);

    final delRes = await repo.softDelete(target.id);
    expect(unwrapFailure(delRes).code, FailureCode.validation);
    expect(unwrap(await repo.list()).length, 11);
  });

  test('tạo tên rỗng bị từ chối; xoá mềm tuỳ chỉnh mất khỏi list', () async {
    final blank = await repo.create(
      const CategoryInput(name: '   ', kind: CategoryKind.expense),
    );
    expect(unwrapFailure(blank).code, FailureCode.validation);

    final custom = unwrap(
      await repo.create(
        const CategoryInput(name: 'Thú cưng', kind: CategoryKind.expense),
      ),
    );
    expect(await repo.softDelete(custom.id), isA<Success<void>>());
    expect(unwrap(await repo.list()).length, 11);

    final row = await (db.select(
      db.categories,
    )..where((c) => c.id.equals(custom.id))).getSingle();
    expect(row.deletedAt, isNotNull);
  });
}
