import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';

/// `AiGateway` dùng dio cho chế độ B (hợp đồng v1).
///
/// Không ném exception ra ngoài ranh giới data (§6.4 luật 2), không log body,
/// ảnh hay token (NFR-14). Mọi kết quả đều là bản nháp (BR-01).
class AiClient implements AiGateway, AiClassifyGateway {
  AiClient(Dio dio, String baseUrl, [this._token = '']) {
    _dio = dio
      ..options = BaseOptions(
        baseUrl: _normalizeBaseUrl(baseUrl),
        connectTimeout: const Duration(seconds: 2),
        receiveTimeout: const Duration(seconds: 9),
        sendTimeout: const Duration(seconds: 9),
        headers: _token.isEmpty
            ? const <String, dynamic>{}
            : <String, dynamic>{'Authorization': 'Bearer $_token'},
      );
  }

  late final Dio _dio;
  final String _token;

  static String _normalizeBaseUrl(String url) =>
      url.replaceFirst(RegExp(r'/+$'), '');

  @override
  Future<Result<AiHealth>> health() => _request<AiHealth>(
    path: '/v1/health',
    method: 'GET',
    parse: (body) => AiHealth.fromJson(_asMap(body)),
  );

  @override
  Future<Result<AiExtraction>> extractText(AiTextRequest request) =>
      _request<AiExtraction>(
        path: '/v1/extract/text',
        method: 'POST',
        data: request.toJson(),
        parse: (body) => AiExtraction.fromJson(_asMap(body)),
      );

  @override
  Future<Result<AiExtraction>> extractImage(AiImageRequest request) =>
      _request<AiExtraction>(
        path: '/v1/extract/image',
        method: 'POST',
        data: FormData.fromMap(<String, dynamic>{
          'file': MultipartFile.fromBytes(
            request.bytes,
            filename: request.filename,
          ),
          'now': request.now.toIso8601String(),
          'timezone': request.timezone,
          'context': jsonEncode(request.contextToJson()),
        }),
        parse: (body) => AiExtraction.fromJson(_asMap(body)),
      );

  @override
  Future<Result<AiClassifyResult>> classify(AiClassifyRequest request) =>
      _request<AiClassifyResult>(
        path: '/v1/classify',
        method: 'POST',
        data: request.toJson(),
        parse: (body) => AiClassifyResult.fromJson(_asMap(body)),
      );

  Future<Result<T>> _request<T>({
    required String path,
    required String method,
    Object? data,
    required T Function(Object? body) parse,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        options: Options(method: method),
      );
      return Success<T>(parse(response.data));
    } on DioException catch (e) {
      return _mapDioException<T>(e);
    } catch (e) {
      return Failure<T>(
        FailureCode.aiInvalidResponse,
        'Dịch vụ AI trả dữ liệu không hợp lệ.',
        e,
      );
    }
  }

  static Map<String, dynamic> _asMap(Object? body) {
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    if (body is String) {
      final decoded = jsonDecode(body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    throw const FormatException('Response AI phải là object JSON');
  }

  static Map<String, dynamic>? _envelope(DioException e) {
    final data = e.response?.data;
    try {
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      if (data is String) {
        final decoded = jsonDecode(data);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Envelope hỏng thì vẫn map theo status/loại lỗi.
    }
    return null;
  }

  static String _statusToCode(int? status) => switch (status) {
    401 => FailureCode.unauthorized,
    413 => FailureCode.payloadTooLarge,
    415 => FailureCode.unsupportedMedia,
    422 => FailureCode.imageUnreadable,
    503 => FailureCode.aiUnavailable,
    504 => FailureCode.timeout,
    _ => FailureCode.network,
  };

  static String _messageFor(String code) => switch (code) {
    FailureCode.aiUnavailable => 'Dịch vụ AI chưa sẵn sàng.',
    FailureCode.timeout => 'Dịch vụ AI không phản hồi kịp thời.',
    FailureCode.unauthorized => 'Không thể xác thực với dịch vụ AI.',
    FailureCode.payloadTooLarge => 'Ảnh quá lớn.',
    FailureCode.unsupportedMedia => 'Định dạng ảnh không được hỗ trợ.',
    FailureCode.imageUnreadable => 'Ảnh khó đọc, hãy chụp lại hoặc nhập tay.',
    FailureCode.aiInvalidResponse => 'Dịch vụ AI trả dữ liệu không hợp lệ.',
    _ => 'Không thể kết nối tới dịch vụ AI.',
  };

  static Failure<T> _mapDioException<T>(DioException e) {
    late final String code;
    if (e.error is FormatException) {
      // JSON hỏng bị dio transformer chặn trước khi parse DTO.
      code = FailureCode.aiInvalidResponse;
    } else {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.transformTimeout:
          code = FailureCode.timeout;
        case DioExceptionType.badResponse:
          final envelope = _envelope(e);
          final status = e.response?.statusCode;
          code = switch (envelope?['code']) {
            'model_unavailable' ||
            'ocr_unavailable' ||
            'invalid_model_output' => FailureCode.aiUnavailable,
            'unauthorized' => FailureCode.unauthorized,
            'payload_too_large' => FailureCode.payloadTooLarge,
            'unsupported_media' => FailureCode.unsupportedMedia,
            'image_unreadable' => FailureCode.imageUnreadable,
            'timeout' => FailureCode.timeout,
            _ => _statusToCode(status),
          };
        default:
          code = FailureCode.network;
      }
    }

    final envelope = _envelope(e);
    final serverMessage = envelope?['message'];
    final message = serverMessage is String && serverMessage.isNotEmpty
        ? serverMessage
        : _messageFor(code);
    return Failure<T>(code, message, e);
  }
}
