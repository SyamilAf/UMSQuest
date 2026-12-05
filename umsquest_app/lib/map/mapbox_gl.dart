import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

// Web only (imported only by CampusMapWebScreen): the small part of Mapbox
// GL JS the campus map uses. GL JS itself is loaded by web/index.html from
// Mapbox's CDN, pinned to an exact version.

/// Whether this browser can draw WebGL at all (GL JS needs it).
bool browserSupportsWebGl() {
  try {
    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement;
    return canvas.getContext('webgl2') != null || canvas.getContext('webgl') != null;
  } catch (_) {
    return false;
  }
}

/// Waits for index.html's deferred GL JS script. False if it hasn't
/// arrived within [timeout] (blocked, offline, or failed its integrity check).
Future<bool> waitForGlJs({Duration timeout = const Duration(seconds: 12)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!globalContext.has('mapboxgl')) {
    if (DateTime.now().isAfter(deadline)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return true;
}

@JS('mapboxgl')
external _GlNamespace get _mapboxgl;

extension type _GlNamespace._(JSObject _) implements JSObject {
  external set accessToken(String value);
}

void setGlAccessToken(String token) => _mapboxgl.accessToken = token;

/// A Mapbox GL JS map (mapboxgl.Map).
@JS('mapboxgl.Map')
extension type GlMap._(JSObject _) implements JSObject {
  external GlMap(JSObject options);

  external void on(String type, JSFunction listener);
  @JS('on')
  external void onLayer(String type, String layerId, JSFunction listener);
  external void remove();
  external void resize();
  external void setStyle(String style, [JSObject? options]);
  external bool isStyleLoaded();

  external bool hasImage(String id);
  external void addImage(String id, JSObject image, [JSObject? options]);

  external JSObject? getSource(String id);
  external void addSource(String id, JSObject source);
  external JSObject? getLayer(String id);
  external void addLayer(JSObject layer, [String? beforeId]);
  external void setPaintProperty(String layerId, String name, JSAny? value);
  external void setLayoutProperty(String layerId, String name, JSAny? value);

  external void easeTo(JSObject options);
  external void flyTo(JSObject options);
  external void fitBounds(JSAny bounds, [JSObject? options]);

  /// The camera [fitBounds] would move to (null if the bounds don't fit).
  external GlCameraOptions? cameraForBounds(JSAny bounds, [JSObject? options]);
  external void stop();
  external double getBearing();
  external double getPitch();
  external double getZoom();
  external GlLngLat getCenter();
  external web.HTMLElement getCanvas();
}

extension type GlCameraOptions._(JSObject _) implements JSObject {
  external double? get zoom;
}

extension type GlLngLat._(JSObject _) implements JSObject {
  external double get lng;
  external double get lat;
}

extension type _GlGeoJsonSource._(JSObject _) implements JSObject {
  external void setData(JSAny data);
}

/// A map event: originalEvent is set when the player caused it (a
/// gesture), and features when a layer was tapped.
extension type GlEvent._(JSObject _) implements JSObject {
  external JSObject? get originalEvent;
  external JSArray<JSObject>? get features;
  external JSObject? get error;
}

extension GlMapHelpers on GlMap {
  /// Sets a GeoJSON source's data, if the source exists.
  void setGeoJson(String sourceId, Map<String, Object?> data) {
    final source = getSource(sourceId);
    if (source == null) return;
    (source as _GlGeoJsonSource).setData(data.jsify()!);
  }

  void addGeoJsonSource(String id, Map<String, Object?> data) {
    if (getSource(id) != null) return;
    addSource(id, {'type': 'geojson', 'data': data}.jsify()! as JSObject);
  }

  /// Adds [layer] unless it's there; with [beforeId], under that layer.
  void addLayerIfMissing(Map<String, Object?> layer, [String? beforeId]) {
    if (getLayer(layer['id']! as String) != null) return;
    addLayer(layer.jsify()! as JSObject, beforeId);
  }

  void easeCamera(Map<String, Object?> options) => easeTo(options.jsify()! as JSObject);

  void listen(String type, void Function(GlEvent event) handler) => on(type, ((GlEvent e) => handler(e)).toJS);

  void listenLayer(String type, String layerId, void Function(GlEvent event) handler) =>
      onLayer(type, layerId, ((GlEvent e) => handler(e)).toJS);
}

/// The first tapped feature's properties, as Dart values.
Map<String, Object?>? firstFeatureProperties(GlEvent event) {
  final features = event.features?.toDart;
  if (features == null || features.isEmpty) return null;
  final properties = features.first.getProperty<JSAny?>('properties'.toJS).dartify();
  if (properties is! Map) return null;
  return properties.map((key, value) => MapEntry(key.toString(), value));
}

/// Creates a map in [container] (an element already on the page, with a size).
GlMap createGlMap(web.HTMLElement container, Map<String, Object?> options) {
  final jsOptions = options.jsify()! as JSObject;
  jsOptions.setProperty('container'.toJS, container);
  return GlMap(jsOptions);
}

/// Decodes PNG bytes (the pin art from map_marker_art.dart) into an image
/// GL JS can take with addImage.
Future<web.HTMLImageElement> decodePng(Uint8List bytes) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'image/png'));
  final url = web.URL.createObjectURL(blob);
  final image = web.HTMLImageElement();
  try {
    image.src = url;
    await image.decode().toDart;
    return image;
  } finally {
    // The decoded image keeps its pixels; the link isn't needed any more.
    web.URL.revokeObjectURL(url);
  }
}
