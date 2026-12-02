import 'dart:js_interop';

@JS('openSignBridgeLandmarkTracker')
external void _openLandmarkTracker();

void openLandmarkTracker() => _openLandmarkTracker();
