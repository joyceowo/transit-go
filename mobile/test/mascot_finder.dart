import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder resizedAsset(AssetImage asset) => find.byWidgetPredicate((widget) {
  if (widget is! Image || widget.image is! ResizeImage) return false;
  final image = widget.image as ResizeImage;
  return image.imageProvider == asset &&
      image.width != null &&
      image.width! > 0 &&
      image.width! < 1478;
});
