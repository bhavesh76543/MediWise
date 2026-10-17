import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';

class ImageCropScreen extends StatefulWidget {
  const ImageCropScreen({
    super.key,
    required this.imageBytes,
  });

  final Uint8List imageBytes;

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  final _controller = CropController();
  bool _isCropping = false;

  void _crop() {
    setState(() => _isCropping = true);
    _controller.crop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crop image'),
        actions: [
          TextButton(
            onPressed: _isCropping ? null : _crop,
            child: const Text('Use'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ColoredBox(
              color: Colors.black,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 16, 28, 16),
                child: Crop(
                  controller: _controller,
                  image: widget.imageBytes,
                  baseColor: Colors.black,
                  initialRectBuilder: InitialRectBuilder.withSizeAndRatio(
                    size: 0.72,
                  ),
                  maskColor: Colors.black.withValues(alpha: 0.55),
                  cornerDotBuilder: (size, edgeAlignment) {
                    return const DotControl(
                      color: Colors.white,
                      padding: 4,
                    );
                  },
                  onCropped: (result) {
                    switch (result) {
                      case CropSuccess(:final croppedImage):
                        Navigator.pop(context, croppedImage);
                      case CropFailure(:final cause):
                        setState(() => _isCropping = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Crop failed: $cause')),
                        );
                    }
                  },
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isCropping ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _isCropping ? null : _crop,
                      child: Text(_isCropping ? 'Cropping...' : 'Use cropped area'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
