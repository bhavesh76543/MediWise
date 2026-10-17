import 'package:image_picker/image_picker.dart';

class PickedMedia {
  const PickedMedia({
    required this.name,
    required this.source,
    this.path,
    this.bytes,
  });

  final String name;
  final String source;
  final String? path;
  final List<int>? bytes;
}

class MediaPickerService {
  MediaPickerService({ImagePicker? imagePicker})
      : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  Future<PickedMedia?> pickImageFromCamera() async {
    final image = await _imagePicker.pickImage(source: ImageSource.camera);
    if (image == null) {
      return null;
    }

    return PickedMedia(
      name: image.name,
      source: 'camera',
      path: image.path,
      bytes: await image.readAsBytes(),
    );
  }

  Future<PickedMedia?> pickImageFromGallery() async {
    final image = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (image == null) {
      return null;
    }

    return PickedMedia(
      name: image.name,
      source: 'gallery',
      path: image.path,
      bytes: await image.readAsBytes(),
    );
  }
}
