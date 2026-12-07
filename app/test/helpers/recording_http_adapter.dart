import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Một request đã đi qua adapter — đủ để assert method, URL, header, body và
/// timeout mà không cần mạng thật (FR-CAP-06).
class RecordedRequest {
  const RecordedRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.data,
    required this.connectTimeout,
    required this.receiveTimeout,
    required this.sendTimeout,
  });

  final String method;
  final String url;
  final Map<String, dynamic> headers;
  final Object? data;
  final Duration? connectTimeout;
  final Duration? receiveTimeout;
  final Duration? sendTimeout;
}

/// Adapter ghi lại request và trả response cố định; có thể ném [errorToThrow]
/// để mô phỏng timeout/lỗi mạng. Không gửi ra ngoài máy (FR-CAP-06).
class RecordingHttpAdapter implements HttpClientAdapter {
  RecordingHttpAdapter({
    this.body = const <String, dynamic>{},
    this.statusCode = 200,
    this.errorToThrow,
  });

  /// JSON đã encode sẵn (chuỗi) hoặc object/ list sẽ được `jsonEncode`.
  final Object? body;
  final int statusCode;
  final Object? errorToThrow;

  final List<RecordedRequest> requests = <RecordedRequest>[];

  RecordedRequest get lastRequest => requests.last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(
      RecordedRequest(
        method: options.method,
        url: options.uri.toString(),
        headers: Map<String, dynamic>.from(options.headers),
        data: options.data,
        connectTimeout: options.connectTimeout,
        receiveTimeout: options.receiveTimeout,
        sendTimeout: options.sendTimeout,
      ),
    );

    if (errorToThrow != null) throw errorToThrow!;

    final text = body is String ? body as String : jsonEncode(body);
    return ResponseBody.fromBytes(
      utf8.encode(text),
      statusCode,
      headers: <String, List<String>>{
        'content-type': <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
