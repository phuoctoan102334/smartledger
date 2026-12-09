// Nén ảnh ở phía app trước khi upload: cạnh dài ≤ 1600, JPEG quality 85.
// Mã hoá lại từ pixels nên mọi EXIF (GPS/orientation) bị loại bỏ (BR-13).

import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:smartledger/core/result.dart';

class PreparedImage {
  const PreparedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

class ImagePreparer {
  const ImagePreparer({this.maxBytes = 10 * 1024 * 1024, this.maxEdge = 1600});

  final int maxBytes;
  final int maxEdge;

  Result<PreparedImage> prepare(List<int> raw) {
    if (raw.isEmpty) {
      return const Failure(FailureCode.validation, 'Ảnh rỗng.');
    }
    if (raw.length > maxBytes) {
      return const Failure(
        FailureCode.payloadTooLarge,
        'Ảnh vượt quá 10 MB.',
      );
    }
    try {
      final decoded = img.decodeImage(Uint8List.fromList(raw));
      if (decoded == null) {
        return const Failure(FailureCode.validation, 'Không đọc được ảnh.');
      }
      final upright = img.bakeOrientation(decoded);
      // bakeOrientation chỉ xoá tag orientation; encodeJpg ghi lại phần EXIF
      // còn lại (GPS...). Phải xoá hoàn toàn trước khi nén (R-08/BR-13).
      upright.exif = img.ExifData();
      final longest = upright.width > upright.height
          ? upright.width
          : upright.height;
      if (longest <= maxEdge) {
        final encoded = img.encodeJpg(upright, quality: 85);
        return Success(
          PreparedImage(
            bytes: encoded,
            width: upright.width,
            height: upright.height,
          ),
        );
      }
      final scale = maxEdge / longest;
      final width = (upright.width * scale).round().clamp(1, maxEdge);
      final height = (upright.height * scale).round().clamp(1, maxEdge);
      final resized = img.copyResize(
        upright,
        width: width,
        height: height,
        interpolation: img.Interpolation.average,
      );
      resized.exif = img.ExifData();
      return Success(
        PreparedImage(
          bytes: img.encodeJpg(resized, quality: 85),
          width: width,
          height: height,
        ),
      );
    } catch (e) {
      return Failure(FailureCode.validation, 'Không xử lý được ảnh.', e);
    }
  }
}
