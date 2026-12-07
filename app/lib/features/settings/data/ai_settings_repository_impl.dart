import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/ai_settings_repository.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';

/// Cài đặt AI (FR-SET-02): mode/URL là khoá/giá trị trong `AppSettings`,
/// token chỉ đi qua [TokenStore]. Mọi lỗi hạ tầng được gói thành [Failure]
/// (§6.4 luật 2), không exception nào thoát ra ngoài repository.
class AiSettingsRepositoryImpl implements AiSettingsRepository {
  const AiSettingsRepositoryImpl(this._db, this._tokens);

  static const String modeKey = 'ai.mode';
  static const String baseUrlKey = 'ai.baseUrl';

  final sql.AppDatabase _db;
  final TokenStore _tokens;

  @override
  Future<Result<AiSettings>> read() async {
    final Map<String, String> stored;
    try {
      final rows = await (_db.select(
        _db.appSettings,
      )..where((r) => r.key.isIn([modeKey, baseUrlKey]))).get();
      stored = {for (final row in rows) row.key: row.value};
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được cài đặt AI.', e);
    }

    final String token;
    try {
      token = await _tokens.readToken() ?? '';
    } catch (e) {
      return Failure(
        FailureCode.network,
        'Không đọc được token từ bộ lưu an toàn.',
        e,
      );
    }

    return Success(
      AiSettings(
        mode: stored[modeKey] == 'b' ? AiMode.b : AiMode.a,
        baseUrl: stored[baseUrlKey] ?? AiSettings.defaultBaseUrl,
        token: token,
      ),
    );
  }

  @override
  Future<Result<void>> save(AiSettings settings) async {
    // Validate trước mọi ghi: URL sai không được đổi CSDL lẫn token.
    final problem = AiSettings.validateBaseUrl(settings.baseUrl);
    if (problem != null) {
      return Failure(
        FailureCode.validation,
        'AI base URL invalid: ${problem.name}',
      );
    }

    try {
      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(
          _db.appSettings,
          <sql.AppSettingsCompanion>[
            sql.AppSettingsCompanion.insert(
              key: modeKey,
              value: settings.mode.name,
            ),
            sql.AppSettingsCompanion.insert(
              key: baseUrlKey,
              value: AiSettings.normalizeBaseUrl(settings.baseUrl),
            ),
          ],
        );
      });
    } catch (e) {
      return Failure(FailureCode.db, 'Không lưu được cài đặt AI.', e);
    }

    try {
      if (settings.token.isEmpty) {
        await _tokens.deleteToken();
      } else {
        await _tokens.writeToken(settings.token);
      }
    } catch (e) {
      return Failure(
        FailureCode.network,
        'Không lưu được token vào bộ lưu an toàn.',
        e,
      );
    }
    return const Success<void>(null);
  }
}
