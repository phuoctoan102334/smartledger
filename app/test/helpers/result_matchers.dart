import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/result.dart';

/// Lấy giá trị của [Success] — fail test ngay nếu là [Failure].
T unwrap<T>(Result<T> result) => switch (result) {
  Success<T> s => s.value,
  Failure<T> f => fail(
    'Mong Success nhưng nhận Failure(${f.code}, ${f.message})',
  ),
};

/// Bắt [Failure] — fail test ngay nếu là [Success].
Failure<T> unwrapFailure<T>(Result<T> result) => switch (result) {
  Failure<T> f => f,
  Success<T> s => fail('Mong Failure nhưng nhận Success(${s.value})'),
};
