import { useEffect, useRef } from 'react';
import mapboxgl from 'mapbox-gl';
import 'mapbox-gl/dist/mapbox-gl.css';
import { CAMPUS_CENTER } from '../data/locationsData';
import { MAPBOX_STYLE as STYLE, MAPBOX_TOKEN as TOKEN } from '../config/mapbox';

const placed = (l) => l && Number.isFinite(l.latitude) && Number.isFinite(l.longitude);

/**
 * The tour-highlight locations on a map. Click a pin to add it to the tour
 * or take it out. Stops are filled; start and end carry a letter.
 * places: [{ id, name, latitude, longitude, visitMinutes, problem }]
 */
export default function TourStopsMap({ places, selected, startId, endId, onToggle, className = '' }) {
  const containerRef = useRef(null);
  const mapRef = useRef(null);
  const fittedRef = useRef(false);
  const onToggleRef = useRef(onToggle);
  onToggleRef.current = onToggle;

  useEffect(() => {
    if (!TOKEN || !containerRef.current) return undefined;
    mapboxgl.accessToken = TOKEN;
    const map = new mapboxgl.Map({
      container: containerRef.current,
      style: STYLE,
      center: [CAMPUS_CENTER.longitude, CAMPUS_CENTER.latitude],
      zoom: 15,
      attributionControl: true,
    });
    map.addControl(new mapboxgl.NavigationControl({ showCompass: false }), 'top-right');
    mapRef.current = map;
    return () => {
      map.remove();
      mapRef.current = null;
    };
  }, []);

  // Frame all the places once they've loaded.
  useEffect(() => {
    const map = mapRef.current;
    const pts = places.filter(placed);
    if (!map || fittedRef.current || pts.length === 0) return;
    fittedRef.current = true;
    const fit = () => {
      map.resize();
      if (pts.length === 1) {
        map.jumpTo({ center: [pts[0].longitude, pts[0].latitude], zoom: 16 });
        return;
      }
      const bounds = new mapboxgl.LngLatBounds();
      pts.forEach((p) => bounds.extend([p.longitude, p.latitude]));
      map.fitBounds(bounds, { padding: 48, maxZoom: 17, duration: 0 });
    };
    if (map.loaded()) fit();
    else map.once('load', fit);
  }, [places]);

  useEffect(() => {
    const map = mapRef.current;
    if (!map) return undefined;
    const markers = places.filter(placed).map((p) => {
      const on = selected.has(p.id);
      const letter = p.id === startId && p.id === endId ? 'S/E' : p.id === startId ? 'S' : p.id === endId ? 'E' : '';
      const el = document.createElement('button');
      el.type = 'button';
      el.className = `tour-pin ${on ? 'on' : ''} ${on && p.problem ? 'problem' : ''} ${letter ? 'ends' : ''}`;
      el.textContent = letter;
      const what = on ? (p.problem ? `in this tour, but ${p.problem.replace(/\.$/, '').toLowerCase()}` : 'in this tour') : 'not in this tour';
      el.title = `${p.name}${p.visitMinutes ? ` · ${p.visitMinutes} min` : ''} (${what})`;
      el.setAttribute('aria-label', `${p.name}, ${what}. ${on ? 'Remove from' : 'Add to'} the tour`);
      el.setAttribute('aria-pressed', on);
      // A stop with a problem can only be taken out, not added back.
      const canToggle = on || !p.problem;
      if (canToggle) {
        el.addEventListener('click', (e) => {
          e.stopPropagation();
          onToggleRef.current?.(p.id);
        });
      } else {
        el.disabled = true;
      }
      return new mapboxgl.Marker({ element: el }).setLngLat([p.longitude, p.latitude]).addTo(map);
    });
    return () => markers.forEach((m) => m.remove());
  }, [places, selected, startId, endId]);

  if (!TOKEN) {
    return (
      <div className={`map-missing ${className}`}>
        <strong>Map unavailable</strong>
        <span>
          Add <code>VITE_MAPBOX_TOKEN</code> to your <code>.env</code> file to see the stops on a map. You can still pick
          them from the list.
        </span>
      </div>
    );
  }

  return (
    <div className={`map-frame ${className}`}>
      <div ref={containerRef} className="map-canvas" />
    </div>
  );
}
