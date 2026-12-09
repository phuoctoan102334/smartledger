import 'package:image_picker/image_picker.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/image_picker_service.dart';

class ImagePickerServiceImpl implements ImagePickerService {
  ImagePickerServiceImpl({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Result<PickedImage>?> pick(ImagePickSource source) async {
    try {
      final file = await _picker.pickImage(
        source: switch (source) {
          ImagePickSource.camera => ImageSource.camera,
          ImagePickSource.gallery => ImageSource.gallery,
        },
      );
      if (file == null) return null;
      return Success(
        PickedImage(
          bytes: await file.readAsBytes(),
          filename: file.name,
          mime: file.mimeType ?? 'image/jpeg',
        ),
      );
    } catch (e) {
      return Failure(FailureCode.validation, 'Không chọn được ảnh.', e);
    }
  }
}
