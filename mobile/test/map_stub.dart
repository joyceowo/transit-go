import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

// Widget tests have no native map view or method channel.
class _TestMap extends MapLibrePlatform {
  @override
  Widget buildView(params, created, gestures) => const SizedBox.expand();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void stubMapView() {
  final original = MapLibrePlatform.createInstance;
  MapLibrePlatform.createInstance = _TestMap.new;
  addTearDown(() => MapLibrePlatform.createInstance = original);
}
