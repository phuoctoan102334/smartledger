import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/providers.dart';

/// Mở CSDL file trong thư mục tài liệu rồi runApp — đường ghi dữ liệu thật
/// (SQLCipher hoãn task repository, xem ADR-0002). Test tự mở
/// [AppDatabase.memory] bằng override, không đi qua hàm này.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final documents = await getApplicationDocumentsDirectory();
  final database = AppDatabase(
    NativeDatabase.createInBackground(File('${documents.path}/smartledger.db')),
  );
  runApp(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: const SmartLedgerApp(),
    ),
  );
}
