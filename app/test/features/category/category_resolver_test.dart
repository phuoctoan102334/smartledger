import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/category/data/category_resolver_impl.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import '../../helpers/result_matchers.dart';

/// Ghi lại request và trả kết quả cố định — fake một chiều cho mode B.
class _FakeClassify implements AiClassifyGateway {
  _FakeClassify(this.result);

  Result<AiClassifyResult> result;
  final requests = <AiClassifyRequest>[];

  @override
  Future<Result<AiClassifyResult>> classify(AiClassifyRequest request) async {
    requests.add(request);
    return result;
  }
}

Result<AiClassifyResult> _classifyResult(
  List<AiClassifySuggestion> suggestions, {
  String mode = 'llm',
}) => Success(
  AiClassifyResult(
    schemaVersion: 1,
    suggestions: suggestions,
    pipelineVersion: 'parser-3.0+qwen+prompt-abcd1234',
    mode: mode,
    latencyMs: 420,
  ),
);

void main() {
  late sql.AppDatabase db;
  late CategoryResolver resolver;

  const catA = 'cat-a';
  const catB = 'cat-b';
  const walletId = 'wallet-1';
  final now = DateTime.utc(2026, 12, 4, 9).millisecondsSinceEpoch;

  setUp(() async {
    db = sql.AppDatabase.memory();
    await db.batch((b) {
      b.insertAll(db.categories, [
        sql.CategoriesCompanion.insert(
          id: catA,
          name: 'Phở',
          kind: 'expense',
          createdAt: now,
          updatedAt: now,
        ),
        sql.CategoriesCompanion.insert(
          id: catB,
          name: 'Đi lại',
          kind: 'expense',
          createdAt: now,
          updatedAt: now,
        ),
      ]);
    });
    resolver = CategoryResolverImpl(db);
  });

  tearDown(() => db.close());

  Future<String?> categoryFor(
    String merchant, {
    String note = '',
    String? walletId,
  }) async {
    final result = await resolver.resolve(
      merchant: merchant,
      note: note,
      walletId: walletId,
    );
    return unwrap(result);
  }

  Future<void> seedRule(
    String id,
    String pattern,
    String matchType,
    String categoryId, {
    int priority = 0,
    String origin = 'user',
    String? walletId,
    bool deleted = false,
  }) {
    return db
        .into(db.categoryRules)
        .insert(
          sql.CategoryRulesCompanion.insert(
            id: id,
            pattern: pattern,
            matchType: matchType,
            categoryId: categoryId,
            createdAt: now,
            updatedAt: now,
            priority: Value(priority),
            origin: Value(origin),
            walletId: Value(walletId),
            deletedAt: Value(deleted ? now : null),
          ),
        );
  }

  Future<void> seedTransaction(
    String id,
    String merchant,
    String categoryId, {
    required int occurredAt,
    bool deleted = false,
  }) {
    return db
        .into(db.transactions)
        .insert(
          sql.TransactionsCompanion.insert(
            id: id,
            walletId: walletId,
            type: 'expense',
            amount: 85000,
            occurredAt: occurredAt,
            categoryId: Value(categoryId),
            merchant: Value(merchant),
            deletedAt: Value(deleted ? now : null),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> seedGrabHistory() async {
    for (var i = 0; i < 3; i++) {
      await seedTransaction(
        'txn-grab-$i',
        'Grab',
        catB,
        occurredAt: now - 1000 * (i + 1),
      );
    }
  }

  test(
    'BR-08 rule người dùng contains thắng lịch sử (ăn phở 45k → catA)',
    () async {
      await seedRule('rule-pho', 'phở', 'contains', catA);
      await seedGrabHistory();

      expect(await categoryFor('ăn phở 45k'), catA);
    },
  );

  test(
    'BR-08 không có rule thì lấy danh mục giao dịch cũ cùng merchant (grab 85k → catB)',
    () async {
      await seedGrabHistory();

      expect(await categoryFor('grab 85k'), catB);
    },
  );

  test(
    'BR-08 không khớp rule lẫn lịch sử thì trả null để UI hỏi (mua lạ 10k)',
    () async {
      await seedRule('rule-pho', 'phở', 'contains', catA);
      await seedGrabHistory();

      expect(await categoryFor('mua lạ 10k'), isNull);
    },
  );

  test('BR-08 priority cao nhất thắng khi nhiều rule cùng khớp', () async {
    await db
        .into(db.categories)
        .insert(
          sql.CategoriesCompanion.insert(
            id: 'cat-c',
            name: 'Khác',
            kind: 'expense',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await seedRule('rule-low', 'pho', 'contains', 'cat-c', priority: 1);
    await seedRule('rule-high', 'phở', 'contains', catA, priority: 9);

    expect(await categoryFor('ăn phở 45k'), catA);
  });

  test(
    'BR-08 chỉ xét rule origin=user, chưa xoá mềm; hỗ trợ exact và regex',
    () async {
      await seedRule(
        'rule-suggested',
        'phở',
        'contains',
        catB,
        origin: 'suggested',
        priority: 99,
      );
      await seedRule('rule-deleted', 'phở', 'contains', catB, deleted: true);
      await seedRule('rule-exact', 'grab', 'exact', catB);
      await seedRule('rule-regex', 'phở|pho', 'regex', catA);

      expect(await categoryFor('ăn phở 45k'), catA);
      expect(await categoryFor('GRAB'), catB);
    },
  );

  test('BR-08 rule theo ví chỉ áp dụng đúng ví', () async {
    await seedRule('rule-vip', 'grab', 'contains', catA, walletId: 'wallet-2');
    await seedGrabHistory();

    expect(await categoryFor('grab 85k', walletId: walletId), catB);
    expect(await categoryFor('grab 85k', walletId: 'wallet-2'), catA);
  });

  test('BR-08 lịch sử bỏ giao dịch xoá mềm, lấy gần nhất còn sống', () async {
    await db
        .into(db.categories)
        .insert(
          sql.CategoriesCompanion.insert(
            id: 'cat-c',
            name: 'Khác',
            kind: 'expense',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await seedTransaction('txn-old', 'GRAB', 'cat-c', occurredAt: now - 3000);
    await seedTransaction(
      'txn-new-deleted',
      'gràb',
      catA,
      occurredAt: now - 1000,
      deleted: true,
    );

    expect(await categoryFor('grab 85k'), 'cat-c');
  });

  test('BR-08 regex không hợp lệ không ném lỗi qua ranh giới data', () async {
    await seedRule('rule-bad', '[', 'regex', catA);

    expect(await categoryFor('grab 85k'), isNull);
  });

  test('FR-CAT-04: không có rule/lịch sử merchant trùng thì dùng classifier cục bộ', () async {
    for (var i = 0; i < 6; i++) {
      await seedTransaction(
        'txn-cafe-$i',
        'Cà phê $i',
        catA,
        occurredAt: now - 1000 * (i + 10),
      );
    }
    for (var i = 0; i < 6; i++) {
      await seedTransaction(
        'txn-grab-$i',
        'Grab $i',
        catB,
        occurredAt: now - 1000 * (i + 20),
      );
    }

    // Merchant mới nhưng token giống lịch sử "Cà phê ..."
    expect(await categoryFor('Cà phê muối'), catA);
  });

  test('FR-CAT-04: rule người dùng vẫn thắng classifier', () async {
    for (var i = 0; i < 6; i++) {
      await seedTransaction(
        'txn-cafe-$i',
        'Cà phê $i',
        catA,
        occurredAt: now - 1000 * (i + 10),
      );
    }
    await seedRule('rule-grab', 'cà phê', 'contains', catB, priority: 10);

    expect(await categoryFor('Cà phê muối'), catB);
  });

  group('FR-CAT-04 mode B — dịch vụ /v1/classify (chỉ khi vẫn null)', () {
    AiClassifySuggestion suggestion(
      String categoryId,
      double confidence,
    ) => AiClassifySuggestion(
      categoryId: categoryId,
      confidence: confidence,
      margin: confidence,
      reason: 'llm',
    );

    test('nhận gợi ý conf ≥ 0.8 và gửi amount/type/context thật', () async {
      final remote = _FakeClassify(
        _classifyResult([suggestion(catA, 0.93)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'Quán lạ',
        note: '',
        amount: 45000,
        type: TxnType.expense,
      );

      expect(unwrap(result), catA);
      final request = remote.requests.single;
      expect(request.merchant, 'Quán lạ');
      expect(request.amount, 45000);
      expect(request.type, 'expense');
      expect(
        request.categories.map((c) => c.id),
        containsAll(<String>[catA, catB]),
      );
    });

    test('conf 0.75 dưới ngưỡng 0.8 → null', () async {
      final remote = _FakeClassify(
        _classifyResult([suggestion(catA, 0.75)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'Quán lạ',
        note: '',
        amount: 10000,
        type: TxnType.expense,
      );

      expect(unwrap(result), isNull);
    });

    test('id ngoài context.categories → bỏ (không tin server tuyệt đối)',
        () async {
      final remote = _FakeClassify(
        _classifyResult([suggestion('cat-hacked', 0.99)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'Quán lạ',
        note: '',
        amount: 10000,
        type: TxnType.expense,
      );

      expect(unwrap(result), isNull);
    });

    test('dịch vụ lỗi → null, không ném exception (§6.4 luật 2)', () async {
      final remote = _FakeClassify(
        const Failure(FailureCode.aiUnavailable, 'down'),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'Quán lạ',
        note: '',
        amount: 10000,
        type: TxnType.expense,
      );

      expect(unwrap(result), isNull);
    });

    test('BR-08: rule người dùng thắng, không hỏi remote', () async {
      await seedRule('rule-pho', 'phở', 'contains', catA);
      final remote = _FakeClassify(
        _classifyResult([suggestion(catB, 0.99)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'ăn phở 45k',
        note: '',
        amount: 45000,
        type: TxnType.expense,
      );

      expect(unwrap(result), catA);
      expect(remote.requests, isEmpty);
    });

    test('BR-08: lịch sử cùng merchant thắng, không hỏi remote', () async {
      await seedGrabHistory();
      final remote = _FakeClassify(
        _classifyResult([suggestion(catA, 0.99)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'grab 85k',
        note: '',
        amount: 85000,
        type: TxnType.expense,
      );

      expect(unwrap(result), catB);
      expect(remote.requests, isEmpty);
    });

    test('BR-08: classifier cục bộ thắng, không hỏi remote', () async {
      for (var i = 0; i < 6; i++) {
        await seedTransaction(
          'txn-cafe-$i',
          'Cà phê $i',
          catA,
          occurredAt: now - 1000 * (i + 10),
        );
      }
      final remote = _FakeClassify(
        _classifyResult([suggestion(catB, 0.99)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'Cà phê muối',
        note: '',
        amount: 25000,
        type: TxnType.expense,
      );

      expect(unwrap(result), catA);
      expect(remote.requests, isEmpty);
    });

    test('transfer không gửi phân loại', () async {
      final remote = _FakeClassify(
        _classifyResult([suggestion(catA, 0.99)]),
      );
      final resolver = CategoryResolverImpl(db, remote: remote);

      final result = await resolver.resolve(
        merchant: 'chuyển tiền',
        note: '',
        amount: 100000,
        type: TxnType.transfer,
      );

      expect(unwrap(result), isNull);
      expect(remote.requests, isEmpty);
    });
  });
}
