// Ranh giới domain của trình chọn ảnh: application không import plugin.

import 'package:smartledger/core/result.dart';

enum ImagePickSource { camera, gallery }

class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.filename,
    required this.mime,
  });

  final List<int> bytes;
  final String filename;
  final String mime;
}

abstract interface class ImagePickerService {
  Future<Result<PickedImage>?> pick(ImagePickSource source);
}
