import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/settings/data/ai_settings_repository_impl.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/ai_settings_repository.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';

import '../../helpers/result_matchers.dart';

/// FR-SET-02: token nằm ở secure storage, không bao giờ vào bảng AppSettings.
/// Fake thay thế platform channel để chạy trong flutter_test.
class FakeTokenStore implements TokenStore {
  FakeTokenStore({this.value, this.failWrites = false, this.failReads = false});

  String? value;
  bool failWrites;
  bool failReads;
  int reads = 0;
  int writes = 0;
  int deletes = 0;

  @override
  Future<String?> readToken() async {
    reads++;
    if (failReads) throw StateError('secure storage read failed');
    return value;
  }

  @override
  Future<void> writeToken(String token) async {
    writes++;
    if (failWrites) throw StateError('secure storage write failed');
    value = token;
  }

  @override
  Future<void> deleteToken() async {
    deletes++;
    if (failWrites) throw StateError('secure storage delete failed');
    value = null;
  }
}

void main() {
  late sql.AppDatabase db;
  late FakeTokenStore tokens;
  late AiSettingsRepository repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    tokens = FakeTokenStore();
    repo = AiSettingsRepositoryImpl(db, tokens);
  });

  tearDown(() => db.close());

  Future<List<sql.AppSetting>> rows() => db.select(db.appSettings).get();

  test('FR-SET-02 mặc định là chế độ A, localhost, không có token', () {
    const settings = AiSettings.defaults;

    expect(settings.mode, AiMode.a);
    expect(settings.baseUrl, 'http://127.0.0.1:8000');
    expect(settings.token, isEmpty);
    expect(settings.isLoopback, isTrue);
    expect(settings.isPrivateHost, isFalse);
    expect(settings.warnsPlaintextLan, isFalse);
  });

  test(
    'FR-SET-02 lưu B + URL/token rồi đọc lại; token chỉ ở TokenStore',
    () async {
      const input = AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://192.168.1.20:8000',
        token: 'secret-token-xyz',
      );

      expect(await repo.save(input), isA<Success<void>>());
      final loaded = unwrap(await repo.read());

      expect(loaded.mode, AiMode.b);
      expect(loaded.baseUrl, 'http://192.168.1.20:8000');
      expect(loaded.token, 'secret-token-xyz');

      final savedRows = await rows();
      expect(savedRows.map((r) => r.key).toSet(), {'ai.mode', 'ai.baseUrl'});
      expect(savedRows.map((r) => r.key), isNot(contains('ai.token')));
      expect(
        savedRows.map((r) => r.value),
        isNot(contains('secret-token-xyz')),
      );
      expect(tokens.value, 'secret-token-xyz');
      expect(tokens.writes, 1);
    },
  );

  test(
    'FR-SET-02 URL sai (ftp/rỗng/không host) → validation, không lưu gì',
    () async {
      const invalid = <String>[
        '',
        '   ',
        'ftp://127.0.0.1:8000',
        'http://',
        'not-a-url',
      ];
      for (final url in invalid) {
        expect(AiSettings.validateBaseUrl(url), isNotNull, reason: url);
        final result = await repo.save(
          AiSettings(mode: AiMode.b, baseUrl: url, token: 'leak-me'),
        );
        expect(unwrapFailure(result).code, FailureCode.validation, reason: url);
      }
      expect(await rows(), isEmpty);
      expect(tokens.writes, 0);
      expect(tokens.value, isNull);
    },
  );

  test(
    'FR-SET-02 URL https/host hợp lệ được chấp nhận, chuẩn hoá dấu /',
    () async {
      final problem = AiSettings.validateBaseUrl(' https://ai.local:8000/// ');
      expect(problem, isNull);

      expect(
        await repo.save(
          const AiSettings(
            mode: AiMode.b,
            baseUrl: ' https://ai.local:8000/// ',
            token: '',
          ),
        ),
        isA<Success<void>>(),
      );
      final loaded = unwrap(await repo.read());
      expect(loaded.baseUrl, 'https://ai.local:8000');
    },
  );

  test(
    'FR-SET-02 cảnh báo HTTP LAN plaintext, không cảnh báo loopback/https',
    () {
      const lan = AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://192.168.1.10:8000',
        token: '',
      );
      expect(lan.isLoopback, isFalse);
      expect(lan.isPrivateHost, isTrue);
      expect(lan.warnsPlaintextLan, isTrue);

      const publicHttp = AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://ai.example.com:8000',
        token: '',
      );
      expect(publicHttp.isPrivateHost, isFalse);
      expect(publicHttp.warnsPlaintextLan, isTrue);

      const https = AiSettings(
        mode: AiMode.b,
        baseUrl: 'https://ai.example.com',
        token: '',
      );
      expect(https.warnsPlaintextLan, isFalse);

      const loopback = AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://localhost:8000',
        token: '',
      );
      expect(loopback.isLoopback, isTrue);
      expect(loopback.warnsPlaintextLan, isFalse);

      // URL đang gõ dở / hỏng không được ném FormatException khi vẽ UI
      // (giá trị chưa hợp lệ sẽ bị validate chặn trước khi lưu).
      const broken = AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://%zz',
        token: '',
      );
      expect(() => broken.warnsPlaintextLan, returnsNormally);
    },
  );

  test(
    'FR-SET-02 lỗi secure storage → Failure(network) có message, không throw',
    () async {
      tokens.failWrites = true;
      final saveResult = await repo.save(
        const AiSettings(
          mode: AiMode.b,
          baseUrl: 'http://127.0.0.1:8000',
          token: 'x',
        ),
      );
      final saveFailure = unwrapFailure(saveResult);
      expect(saveFailure.code, FailureCode.network);
      expect(saveFailure.message, isNotNull);
      expect(saveFailure.message, isNotEmpty);

      tokens.failWrites = false;
      await repo.save(
        const AiSettings(
          mode: AiMode.b,
          baseUrl: 'http://127.0.0.1:8000',
          token: 'x',
        ),
      );
      tokens.failReads = true;
      final readFailure = unwrapFailure(await repo.read());
      expect(readFailure.code, FailureCode.network);
      expect(readFailure.message, isNotNull);
    },
  );

  test('FR-SET-02 tắt về A vẫn giữ token đã lưu (không xoá khoá)', () async {
    await repo.save(
      const AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://127.0.0.1:8000',
        token: 'keep-me',
      ),
    );
    await repo.save(
      const AiSettings(
        mode: AiMode.a,
        baseUrl: 'http://127.0.0.1:8000',
        token: 'keep-me',
      ),
    );

    final loaded = unwrap(await repo.read());
    expect(loaded.mode, AiMode.a);
    expect(loaded.token, 'keep-me');
    expect(tokens.deletes, 0);
  });
}
