import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';

/// Mở CSDL file trong thư mục tài liệu rồi runApp — đường ghi dữ liệu thật
/// (SQLCipher hoãn task repository, xem ADR-0002). Test tự mở
/// [AppDatabase.memory] bằng override, không đi qua hàm này.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final documents = await getApplicationDocumentsDirectory();
  final database = AppDatabase(
    NativeDatabase.createInBackground(File('${documents.path}/smartledger.db')),
  );
  // BR-06: dọn giao dịch đã xoá mềm quá 90 ngày khi mở app (best-effort).
  await TransactionRepositoryImpl(database).purgeSoftDeleted();
  runApp(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: const SmartLedgerApp(),
    ),
  );
}
