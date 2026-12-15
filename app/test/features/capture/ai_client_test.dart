import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/data/ai_client.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';

import '../../helpers/recording_http_adapter.dart';
import '../../helpers/result_matchers.dart';

Map<String, dynamic> _fixture(String name) {
  final file = File('../docs/api/fixtures/$name');
  final source = file.existsSync() ? file : File('docs/api/fixtures/$name');
  return jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
}

AiClient _client(
  RecordingHttpAdapter adapter, {
  String token = '',
  String baseUrl = 'http://127.0.0.1:8000',
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return AiClient(dio, baseUrl, token);
}

AiTextRequest _text({String inputType = 'text'}) => AiTextRequest(
  text: 'ăn phở 45k',
  now: DateTime.parse('2026-12-04T09:30:00+07:00'),
  timezone: 'Asia/Ho_Chi_Minh',
  inputType: inputType,
  categories: const <AiCategoryContext>[
    AiCategoryContext(id: 'c1', name: 'Ăn uống'),
  ],
  recentMerchants: const <String>['Phở 24'],
);

AiImageRequest _image() => AiImageRequest(
  bytes: Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 0xd9]),
  filename: 'receipt.jpg',
  now: DateTime.parse('2026-12-04T09:30:00+07:00'),
  timezone: 'Asia/Ho_Chi_Minh',
  categories: const <AiCategoryContext>[
    AiCategoryContext(id: 'c1', name: 'Ăn uống'),
  ],
);

void main() {
  group('AiClient (FR-CAP-06)', () {
    test('health: GET /v1/health, Bearer token, timeout 2/9/9s', () async {
      final adapter = RecordingHttpAdapter(
        body: _fixture('health_response.json'),
      );
      final client = _client(adapter, token: 'secret-token-xyz');

      expect(client, isA<AiGateway>());
      final health = unwrap(await client.health());

      expect(health.pipelineVersion, contains('prompt-'));
      final request = adapter.lastRequest;
      expect(request.method, 'GET');
      expect(request.url, endsWith('/v1/health'));
      expect(request.headers['Authorization'], 'Bearer secret-token-xyz');
      expect(request.connectTimeout, const Duration(seconds: 2));
      expect(request.receiveTimeout, const Duration(seconds: 9));
      expect(request.sendTimeout, const Duration(seconds: 9));
    });

    test(
      'text: encode text/now/timezone/input_type/context/client, không Authorization khi token rỗng',
      () async {
        final adapter = RecordingHttpAdapter(
          body: _fixture('extract_text_response.json'),
        );
        final client = _client(adapter, baseUrl: 'http://127.0.0.1:8000/');

        final extraction = unwrap(await client.extractText(_text()));
        expect(extraction.items.single.amount, 45000);

        final request = adapter.lastRequest;
        expect(request.method, 'POST');
        expect(request.url, 'http://127.0.0.1:8000/v1/extract/text');
        expect(request.headers.containsKey('Authorization'), isFalse);
        final data = request.data as Map<String, dynamic>;
        expect(
          data.keys,
          containsAll([
            'text',
            'now',
            'timezone',
            'input_type',
            'context',
            'client',
          ]),
        );
        expect(data['text'], 'ăn phở 45k');
        // ISO 8601 có offset: máy CI giờ UTC trả `Z`, máy VN trả `+07:00` —
        // cùng một thời điểm, server có thêm `timezone` để biết "hôm nay".
        expect(
          DateTime.parse(data['now'] as String).toUtc(),
          DateTime.parse('2026-12-04T09:30:00+07:00').toUtc(),
        );
        expect(data['timezone'], 'Asia/Ho_Chi_Minh');
        expect(data['input_type'], 'text');
        expect((data['context'] as Map)['categories'], isA<List>());
        expect(data['client'], isA<Map>());
      },
    );

    test('voice: input_type = voice đi qua cùng route text', () async {
      final adapter = RecordingHttpAdapter(
        body: _fixture('extract_text_response.json'),
      );

      unwrap(await _client(adapter).extractText(_text(inputType: 'voice')));

      expect(adapter.lastRequest.url, endsWith('/v1/extract/text'));
      final data = adapter.lastRequest.data as Map<String, dynamic>;
      expect(data['input_type'], 'voice');
    });

    test('image: multipart file + context, ocr_text và amount int', () async {
      final adapter = RecordingHttpAdapter(
        body: _fixture('extract_image_response.json'),
      );

      final extraction = unwrap(await _client(adapter).extractImage(_image()));
      expect(extraction.ocrText, contains('Tổng cộng'));
      expect(extraction.items.single.amount, isA<int>());
      expect(extraction.items.single.amount, 185000);

      final request = adapter.lastRequest;
      expect(request.method, 'POST');
      expect(request.url, endsWith('/v1/extract/image'));
      final form = request.data as FormData;
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.filename, 'receipt.jpg');
      expect(
        form.fields.map((e) => e.key),
        containsAll(['now', 'timezone', 'context']),
      );
      final context =
          jsonDecode(form.fields.firstWhere((e) => e.key == 'context').value)
              as Map<String, dynamic>;
      expect(context['categories'], isA<List>());
    });

    test(
      '503 model_unavailable → aiUnavailable (theo envelope, không chỉ status)',
      () async {
        final adapter = RecordingHttpAdapter(
          statusCode: 500,
          body: <String, dynamic>{
            'code': 'model_unavailable',
            'message': 'Mô hình LLM chưa sẵn sàng.',
            'retryable': true,
            'request_id': 'req_test',
          },
        );

        final result = await _client(adapter).extractText(_text());

        expect(unwrapFailure(result).code, FailureCode.aiUnavailable);
      },
    );

    test('timeout → Failure(timeout), client không ném', () async {
      final adapter = RecordingHttpAdapter(
        errorToThrow: DioException.connectionTimeout(
          timeout: const Duration(seconds: 2),
          requestOptions: RequestOptions(path: '/v1/health'),
        ),
      );

      final result = await _client(adapter).health();

      expect(unwrapFailure(result).code, FailureCode.timeout);
    });

    test('JSON hỏng → aiInvalidResponse', () async {
      final adapter = RecordingHttpAdapter(body: '{broken json');

      final result = await _client(adapter).health();

      expect(unwrapFailure(result).code, FailureCode.aiInvalidResponse);
    });

    test(
      'amount lẻ → aiInvalidResponse, không cắt thành đồng (BR-02)',
      () async {
        final json = _fixture('extract_text_response.json');
        (json['items'] as List).first['amount'] = 45000.5;
        final adapter = RecordingHttpAdapter(body: json);

        final result = await _client(adapter).extractText(_text());

        expect(unwrapFailure(result).code, FailureCode.aiInvalidResponse);
      },
    );

    test(
      '401/413/415 → unauthorized/payloadTooLarge/unsupportedMedia',
      () async {
        const expected = <int, String>{
          401: FailureCode.unauthorized,
          413: FailureCode.payloadTooLarge,
          415: FailureCode.unsupportedMedia,
        };
        for (final entry in expected.entries) {
          final adapter = RecordingHttpAdapter(
            statusCode: entry.key,
            body: <String, dynamic>{
              'code': 'generic',
              'message': 'lỗi',
              'retryable': false,
              'request_id': 'req_test',
            },
          );

          final result = await _client(adapter).extractText(_text());

          expect(
            unwrapFailure(result).code,
            entry.value,
            reason: 'HTTP ${entry.key}',
          );
        }
      },
    );

    test('lỗi mạng / exception lạ → network, không ném ra ngoài', () async {
      final offline = RecordingHttpAdapter(
        errorToThrow: DioException.connectionError(
          requestOptions: RequestOptions(path: '/v1/health'),
          reason: 'offline',
        ),
      );
      expect(
        unwrapFailure(await _client(offline).health()).code,
        FailureCode.network,
      );

      final strange = RecordingHttpAdapter(errorToThrow: StateError('boom'));
      final result = await _client(strange).extractText(_text());
      expect(result, isA<Failure<AiExtraction>>());
    });

    test('không log token hay nội dung request (NFR-14)', () async {
      final logs = <String>[];
      final adapter = RecordingHttpAdapter(
        statusCode: 401,
        body: <String, dynamic>{'code': 'unauthorized', 'message': 'lỗi'},
      );

      final future = runZonedGuarded<Future<Result<AiExtraction>>>(
        () =>
            _client(adapter, token: 'super-secret-token').extractText(_text()),
        (error, stack) => fail('AiClient ném exception: $error'),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => logs.add(line),
        ),
      );
      final result = await future!;

      expect(unwrapFailure(result).code, FailureCode.unauthorized);
      expect(
        jsonEncode(adapter.lastRequest.data),
        isNot(contains('super-secret-token')),
      );
      expect(logs.join('\n'), isNot(contains('super-secret-token')));
      expect(logs.join('\n'), isNot(contains('ăn phở 45k')));
    });

    test('classify: POST /v1/classify với body đúng hợp đồng (FR-CAT-04)',
        () async {
      final adapter = RecordingHttpAdapter(
        body: _fixture('classify_response.json'),
      );
      final client = _client(adapter);

      expect(client, isA<AiClassifyGateway>());
      final result = await client.classify(
        const AiClassifyRequest(
          merchant: 'PHO 24',
          note: 'pho bo',
          amount: 45000,
          type: 'expense',
        ),
      );

      final parsed = unwrap(result);
      expect(parsed.mode, 'llm');
      expect(parsed.suggestions.first.categoryId, 'cat-food');

      final request = adapter.lastRequest;
      expect(request.method, 'POST');
      expect(request.url, endsWith('/v1/classify'));
      final data = request.data as Map<String, dynamic>;
      expect(data['merchant'], 'PHO 24');
      expect(data['amount'], 45000);
      expect(data['amount'], isA<int>());
      expect(data['type'], 'expense');
      expect(
        (data['context'] as Map<String, dynamic>)['recent_merchants'],
        isEmpty,
      );
    });
  });
}
