import { useEffect, useRef } from 'react';
import mapboxgl from 'mapbox-gl';
import 'mapbox-gl/dist/mapbox-gl.css';
import { CAMPUS_CENTER } from '../data/locationsData';
import { MAPBOX_STYLE as STYLE, MAPBOX_TOKEN as TOKEN } from '../config/mapbox';

const valid = (p) => p && Number.isFinite(p.latitude) && Number.isFinite(p.longitude);

/**
 * Click anywhere (or drag the pin) to set a location's coordinates.
 * Other locations are shown as small dots so duplicates are easy to spot.
 * readOnly: just shows the pin (used in the details panel and preview).
 */
export default function MapPicker({ value, onChange, others = [], readOnly = false, zoom = 16, className = '' }) {
  const containerRef = useRef(null);
  const mapRef = useRef(null);
  const markerRef = useRef(null);
  const onChangeRef = useRef(onChange);
  onChangeRef.current = onChange;

  // Create the map once.
  useEffect(() => {
    if (!TOKEN || !containerRef.current) return undefined;
    mapboxgl.accessToken = TOKEN;
    const start = valid(value) ? value : CAMPUS_CENTER;
    const map = new mapboxgl.Map({
      container: containerRef.current,
      style: STYLE,
      center: [start.longitude, start.latitude],
      zoom: valid(value) ? zoom : 15,
      attributionControl: true,
      interactive: true,
      cooperativeGestures: readOnly,
    });
    map.addControl(new mapboxgl.NavigationControl({ showCompass: false }), 'top-right');
    if (!readOnly) {
      map.getCanvas().style.cursor = 'crosshair';
      map.on('click', (e) => onChangeRef.current?.({ latitude: e.lngLat.lat, longitude: e.lngLat.lng }));
    }
    mapRef.current = map;
    return () => {
      map.remove();
      mapRef.current = null;
      markerRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Keep the pin in sync with the value (map click, drag, or typed numbers).
  useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    if (!valid(value)) {
      markerRef.current?.remove();
      markerRef.current = null;
      return;
    }
    const lngLat = [value.longitude, value.latitude];
    if (!markerRef.current) {
      const marker = new mapboxgl.Marker({ color: '#16b97a', draggable: !readOnly }).setLngLat(lngLat).addTo(map);
      marker.on('dragend', () => {
        const p = marker.getLngLat();
        onChangeRef.current?.({ latitude: p.lat, longitude: p.lng });
      });
      markerRef.current = marker;
    } else {
      markerRef.current.setLngLat(lngLat);
    }
    if (!map.getBounds()?.contains(lngLat)) map.easeTo({ center: lngLat, duration: 600 });
  }, [value?.latitude, value?.longitude, readOnly]); // eslint-disable-line react-hooks/exhaustive-deps

  // Faint dots for the other locations.
  useEffect(() => {
    const map = mapRef.current;
    if (!map) return undefined;
    const markers = others
      .filter(valid)
      .map((o) => {
        const el = document.createElement('div');
        el.className = 'map-dot';
        el.title = o.name;
        return new mapboxgl.Marker({ element: el }).setLngLat([o.longitude, o.latitude]).addTo(map);
      });
    return () => markers.forEach((m) => m.remove());
  }, [others]);

  if (!TOKEN) {
    return (
      <div className={`map-missing ${className}`}>
        <strong>Map unavailable</strong>
        <span>
          Add <code>VITE_MAPBOX_TOKEN</code> to your <code>.env</code> file to pick locations on the map. You can still
          type the coordinates.
        </span>
      </div>
    );
  }

  return (
    <div className={`map-frame ${className}`}>
      <div ref={containerRef} className="map-canvas" />
      {!readOnly && (
        <button
          type="button"
          className="map-recenter"
          onClick={() =>
            mapRef.current?.flyTo({
              center: valid(value)
                ? [value.longitude, value.latitude]
                : [CAMPUS_CENTER.longitude, CAMPUS_CENTER.latitude],
              zoom: 16,
            })
          }
        >
          {valid(value) ? 'Go to pin' : 'Campus'}
        </button>
      )}
    </div>
  );
}
