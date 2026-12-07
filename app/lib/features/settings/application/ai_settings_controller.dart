import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';

/// Trạng thái cài đặt AI (FR-SET-02): đọc khi khởi tạo, lưu xong cập nhật
/// state rồi invalidate gateway/health để chúng dùng URL/token mới.
class AiSettingsController extends AsyncNotifier<AiSettings> {
  @override
  Future<AiSettings> build() async {
    final result = await ref.read(aiSettingsRepositoryProvider).read();
    return switch (result) {
      Success(:final value) => value,
      Failure() => AiSettings.defaults,
    };
  }

  Future<Result<void>> save(AiSettings settings) async {
    final result = await ref.read(aiSettingsRepositoryProvider).save(settings);
    if (result case Success<void>()) {
      state = AsyncData(
        settings.copyWith(
          baseUrl: AiSettings.normalizeBaseUrl(settings.baseUrl),
        ),
      );
      ref.invalidate(aiGatewayProvider);
      ref.invalidate(aiHealthProvider);
    }
    return result;
  }
}
