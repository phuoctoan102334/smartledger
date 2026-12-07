import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';

/// Kho cài đặt AI (FR-SET-02) — domain thuần; impl nằm ở `data/`.
abstract interface class AiSettingsRepository {
  /// Đọc mode/URL từ CSDL và token từ `TokenStore`.
  Future<Result<AiSettings>> read();

  /// Ghi mode/URL và token; URL sai → `Failure(validation)`, không ghi gì.
  Future<Result<void>> save(AiSettings settings);
}
