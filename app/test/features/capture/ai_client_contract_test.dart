import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/data/ai_client.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';

import '../../helpers/recording_http_adapter.dart';
import '../../helpers/result_matchers.dart';

/// FR-CAP-06: fixture là nguồn sự thật chung của contract test Python và Dart;
/// đọc trực tiếp từ `docs/api/fixtures`, không copy vào cây test.
Map<String, dynamic> fixture(String name) {
  final file = File('../docs/api/fixtures/$name');
  final source = file.existsSync() ? file : File('docs/api/fixtures/$name');
  return jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  group('AiClient contract vs fixtures (FR-CAP-06)', () {
    test(
      'extract_text_response.json: amount int 45000, pipeline có prompt-',
      () {
        final extraction = AiExtraction.fromJson(
          fixture('extract_text_response.json'),
        );

        expect(extraction.items, hasLength(1));
        expect(extraction.items.single.amount, 45000);
        expect(extraction.items.single.amount, isA<int>());
        expect(extraction.pipelineVersion, contains('prompt-'));
        expect(extraction.schemaVersion, 1);
        expect(extraction.mode, 'llm');
        expect(extraction.latencyMs, 1840);
        expect(extraction.warnings, isEmpty);
        expect(extraction.diagnostics['llm_attempts'], 1);
        expect(extraction.ocrText, isNull);
        expect(extraction.items.single.confidence['amount'], isA<double>());
        expect(extraction.items.single.confidence['amount'], 0.98);
        expect(extraction.items.single.evidence.amountText, '45k');
      },
    );

    test('extract_image_response.json: ocr_text và amount int', () {
      final extraction = AiExtraction.fromJson(
        fixture('extract_image_response.json'),
      );

      expect(extraction.ocrText, contains('PHỞ 24'));
      expect(extraction.items.single.amount, isA<int>());
      expect(extraction.items.single.amount, 185000);
      expect(extraction.diagnostics['ocr_engine'], 'paddle');
    });

    test('health_response.json: pipeline/model/capabilities', () {
      final health = AiHealth.fromJson(fixture('health_response.json'));

      expect(health.status, 'ok');
      expect(health.pipelineVersion, contains('prompt-'));
      expect(health.llmModel, 'qwen2.5:3b-instruct-q4_K_M');
      expect(health.ocrModel, 'paddle:vi');
      expect(health.supportsText, isTrue);
      expect(health.supportsImage, isTrue);
      expect(health.supportsVoice, isFalse);
    });

    test('error_model_unavailable.json: envelope → aiUnavailable', () async {
      final adapter = RecordingHttpAdapter(
        statusCode: 503,
        body: fixture('error_model_unavailable.json'),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = AiClient(dio, 'http://127.0.0.1:8000', 'token');

      final result = await client.health();

      expect(unwrapFailure(result).code, FailureCode.aiUnavailable);
    });

    test(
      'amount không nguyên bị từ chối (BR-02): không cắt số thực thành tiền',
      () {
        final json = fixture('extract_text_response.json');
        (json['items'] as List).first['amount'] = 45000.5;

        expect(
          () => AiExtraction.fromJson(json),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test('amount int lớn hơn 2^53 giữ nguyên, không qua double (BR-02)', () {
      final json = fixture('extract_text_response.json');
      const big = 9007199254740993;
      (json['items'] as List).first['amount'] = big;

      expect(AiExtraction.fromJson(json).items.single.amount, big);
    });
  });
}
