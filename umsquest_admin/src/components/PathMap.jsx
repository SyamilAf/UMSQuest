import { useEffect, useMemo, useRef, useState } from 'react';
import mapboxgl from 'mapbox-gl';
import 'mapbox-gl/dist/mapbox-gl.css';
import { CAMPUS_CENTER } from '../data/locationsData';
import { CAMPUS_PATH_TYPES, SNAP_METERS, formatPathLength, pathJoints, pathTypeOf, pointDistance, pointKey } from '../data/campusPathsData';
import { MAPBOX_STYLE as STYLE, MAPBOX_TOKEN as TOKEN } from '../config/mapbox';

const EMPTY = { type: 'FeatureCollection', features: [] };
const TYPE_COLOR = ['match', ['get', 'type'], ...CAMPUS_PATH_TYPES.flatMap((t) => [t.key, t.color]), '#64748b'];
const validLocation = (p) => p && Number.isFinite(p.latitude) && Number.isFinite(p.longitude);

function pathsGeoJson(paths) {
  return {
    type: 'FeatureCollection',
    features: paths
      .filter((p) => p.points.length >= 2)
      .map((p) => ({
        type: 'Feature',
        properties: { id: p.id, name: p.name, type: p.type, active: p.active, length: p.lengthMeters },
        geometry: { type: 'LineString', coordinates: p.points.map((q) => [q.lng, q.lat]) },
      })),
  };
}

const pointFeature = (p, properties) => ({ type: 'Feature', properties, geometry: { type: 'Point', coordinates: [p.lng, p.lat] } });

/** Joins (shared by two or more shortcuts) and loose ends, as map points. */
function jointsGeoJson(paths) {
  const typeOf = Object.fromEntries(paths.map((p) => [p.id, p.type]));
  const { joins, ends } = pathJoints(paths);
  return {
    type: 'FeatureCollection',
    features: [
      ...joins.map((j) => pointFeature(j, { kind: 'join', count: j.ids.length })),
      ...ends.map((e) => pointFeature(e, { kind: 'end', type: typeOf[e.id] })),
    ],
  };
}

/** The points a new or dragged point can snap onto: every point of the other active shortcuts. */
function snapTargetsOf(paths) {
  return paths
    .filter((p) => p.active)
    .flatMap((p) => p.points.map((q, i) => ({ lat: q.lat, lng: q.lng, name: p.name, type: p.type, index: i, count: p.points.length })));
}

/** Metres per screen pixel at the map's centre (Mapbox GL uses 512 px tiles). */
const metersPerPixel = (map) => (40075016.686 * Math.cos((map.getCenter().lat * Math.PI) / 180)) / (512 * 2 ** map.getZoom());

function boundsOf(lists) {
  const all = lists.flat();
  if (all.length === 0) return null;
  const b = new mapboxgl.LngLatBounds([all[0].lng, all[0].lat], [all[0].lng, all[0].lat]);
  for (const p of all) b.extend([p.lng, p.lat]);
  return b;
}

/**
 * The Campus Shortcuts map.
 * - Editing (points + onChange): click to add points in walking order, drag
 *   a point to move it, right-click a point to remove it. The other
 *   shortcuts are faint lines and the locations grey dots, for reference.
 *   A new or dragged point within ~5 m of a point of another active shortcut
 *   snaps onto it (exactly the same coordinates), which connects the two;
 *   a ring and the other shortcut's name show where it will snap.
 * - Overview (no points): every shortcut in its type's colour (inactive ones
 *   dashed); hover for its name, click to open it (onPathClick).
 * Both: points shared by shortcuts (joins) are filled dots, and ends that
 * don't join anything are hollow dots.
 */
export default function PathMap({ points = null, onChange, type = 'footpath', paths = [], locations = [], onPathClick, className = '' }) {
  const editable = Array.isArray(points) && typeof onChange === 'function';
  const containerRef = useRef(null);
  const mapRef = useRef(null);
  const markersRef = useRef([]);
  const draggingRef = useRef(null);
  const touchedRef = useRef(false);
  const fittedRef = useRef(false);
  const snapRef = useRef(null);
  const [ready, setReady] = useState(false);

  // Handlers read the latest props through refs (the map is created once).
  const pointsRef = useRef(points);
  pointsRef.current = points;
  const onChangeRef = useRef(onChange);
  onChangeRef.current = onChange;
  const onPathClickRef = useRef(onPathClick);
  onPathClickRef.current = onPathClick;
  const targetsRef = useRef([]);
  targetsRef.current = useMemo(() => (editable ? snapTargetsOf(paths) : []), [editable, paths]);
  // Points of the other shortcuts (active or not): the drawn shortcut's
  // points on one of these are connected.
  const sharedKeys = useMemo(() => new Set(paths.flatMap((p) => p.points.map(pointKey))), [paths]);
  const sharedKeysRef = useRef(sharedKeys);
  sharedKeysRef.current = sharedKeys;

  // Create the map once.
  useEffect(() => {
    if (!TOKEN || !containerRef.current) return undefined;
    mapboxgl.accessToken = TOKEN;
    const map = new mapboxgl.Map({
      container: containerRef.current,
      style: STYLE,
      center: [CAMPUS_CENTER.longitude, CAMPUS_CENTER.latitude],
      zoom: 15.5,
      attributionControl: true,
    });
    map.addControl(new mapboxgl.NavigationControl({ showCompass: false }), 'top-right');
    const popup = new mapboxgl.Popup({ closeButton: false, closeOnClick: false, offset: 10, className: 'path-popup' });
    if (import.meta.env.DEV) containerRef.current.__pathMap = map; // for browser tests

    // Snapping (editing only): the nearest point of another active shortcut
    // within reach. The reach is ~5 m, or a few pixels when zoomed out so
    // that it can still be hit.
    const ringEl = document.createElement('div');
    ringEl.className = 'snap-ring';
    // Never in the way of a click. Inline, or Mapbox sets it back to auto.
    ringEl.style.pointerEvents = 'none';
    const ringLabel = document.createElement('span');
    ringLabel.className = 'snap-label';
    ringEl.appendChild(ringLabel);
    const ring = new mapboxgl.Marker({ element: ringEl });
    const findSnap = (lngLat) => {
      const at = { lat: lngLat.lat, lng: lngLat.lng };
      const reach = Math.max(SNAP_METERS, 6 * metersPerPixel(map));
      let best = null;
      let bestDistance = reach;
      for (const t of targetsRef.current) {
        const d = pointDistance(at, t);
        if (d <= bestDistance) {
          best = t;
          bestDistance = d;
        }
      }
      return best;
    };
    const showRing = (target) => {
      if (!target) {
        ring.remove();
        return;
      }
      const where = target.index === 0 ? 'start' : target.index === target.count - 1 ? 'end' : `point ${target.index + 1}`;
      ringLabel.textContent = `Joins “${target.name}” (${where})`;
      ringEl.style.setProperty('--snap', pathTypeOf(target.type).color);
      // Keep the label inside the map: under the ring near the top, and
      // shifted sideways near the left or right edge.
      const at = map.project([target.lng, target.lat]);
      ringEl.classList.toggle('below', at.y < 64);
      ring.setLngLat([target.lng, target.lat]).addTo(map);
      const half = ringLabel.offsetWidth / 2;
      const width = map.getContainer().clientWidth;
      const shift = Math.max(0, 6 + half - at.x) || Math.min(0, width - 6 - half - at.x);
      ringLabel.style.transform = `translateX(calc(-50% + ${Math.round(shift)}px))`;
    };
    snapRef.current = { findSnap, showRing };

    map.on('load', () => {
      map.addSource('paths', { type: 'geojson', data: EMPTY });
      map.addSource('edit', { type: 'geojson', data: EMPTY });
      map.addSource('joints', { type: 'geojson', data: EMPTY });
      map.addSource('targets', { type: 'geojson', data: EMPTY });
      const line = { 'line-cap': 'round', 'line-join': 'round' };
      map.addLayer({
        id: 'paths-active',
        type: 'line',
        source: 'paths',
        filter: ['==', ['get', 'active'], true],
        layout: line,
        paint: { 'line-color': TYPE_COLOR, 'line-width': editable ? 4 : 5, 'line-opacity': editable ? 0.35 : 0.95 },
      });
      map.addLayer({
        id: 'paths-inactive',
        type: 'line',
        source: 'paths',
        filter: ['!=', ['get', 'active'], true],
        layout: { 'line-join': 'round' },
        paint: { 'line-color': TYPE_COLOR, 'line-width': editable ? 3 : 4, 'line-opacity': editable ? 0.3 : 0.7, 'line-dasharray': [1.5, 1.5] },
      });
      // Wide and invisible: easy to hover and click.
      map.addLayer({ id: 'paths-hit', type: 'line', source: 'paths', paint: { 'line-color': '#000', 'line-opacity': 0.01, 'line-width': 16 } });
      // Points another shortcut can snap onto (editing only).
      map.addLayer({
        id: 'snap-targets',
        type: 'circle',
        source: 'targets',
        paint: { 'circle-radius': 3, 'circle-color': '#ffffff', 'circle-stroke-color': TYPE_COLOR, 'circle-stroke-width': 1.5, 'circle-opacity': 0.9 },
      });
      // Loose ends: hollow, in the type's colour.
      map.addLayer({
        id: 'joints-end',
        type: 'circle',
        source: 'joints',
        filter: ['==', ['get', 'kind'], 'end'],
        paint: { 'circle-radius': editable ? 4 : 5, 'circle-color': '#ffffff', 'circle-stroke-color': TYPE_COLOR, 'circle-stroke-width': 2.5 },
      });
      // Joins: filled.
      map.addLayer({
        id: 'joints-join',
        type: 'circle',
        source: 'joints',
        filter: ['==', ['get', 'kind'], 'join'],
        paint: { 'circle-radius': editable ? 5 : 6, 'circle-color': '#151c33', 'circle-stroke-color': '#ffffff', 'circle-stroke-width': 2 },
      });
      map.addLayer({ id: 'edit-casing', type: 'line', source: 'edit', layout: line, paint: { 'line-color': '#ffffff', 'line-width': 9, 'line-opacity': 0.9 } });
      map.addLayer({ id: 'edit-line', type: 'line', source: 'edit', layout: line, paint: { 'line-color': pathTypeOf(type).color, 'line-width': 5 } });
      setReady(true);
    });

    map.on('mousemove', 'paths-hit', (e) => {
      const f = e.features?.[0];
      if (!f) return;
      if (!editable) map.getCanvas().style.cursor = 'pointer';
      // While a point would snap, its ring and label say enough.
      if (editable && (draggingRef.current !== null || findSnap(e.lngLat))) {
        popup.remove();
        return;
      }
      const t = pathTypeOf(f.properties.type);
      const status = f.properties.active === true || f.properties.active === 'true' ? '' : ' · off';
      popup
        .setLngLat(e.lngLat)
        .setText(`${f.properties.name} · ${t.label} · ${formatPathLength(Number(f.properties.length))}${status}`)
        .addTo(map);
    });
    map.on('mouseleave', 'paths-hit', () => {
      if (!editable) map.getCanvas().style.cursor = '';
      popup.remove();
    });

    if (editable) {
      map.getCanvas().style.cursor = 'crosshair';
      map.on('click', (e) => {
        // A click on a point (or the end of dragging one) isn't a new point.
        if (e.originalEvent?.target?.closest?.('.mapboxgl-marker')) return;
        touchedRef.current = true;
        const snap = findSnap(e.lngLat);
        const at = snap ? { lat: snap.lat, lng: snap.lng } : { lat: e.lngLat.lat, lng: e.lngLat.lng };
        onChangeRef.current?.([...(pointsRef.current ?? []), at]);
      });
      map.on('mousemove', (e) => {
        if (draggingRef.current !== null) return;
        const overPoint = e.originalEvent?.target?.closest?.('.path-vertex');
        const snap = overPoint ? null : findSnap(e.lngLat);
        if (snap) popup.remove();
        showRing(snap);
      });
      map.getCanvasContainer().addEventListener('mouseleave', () => {
        if (draggingRef.current === null) ring.remove();
      });
    } else {
      map.on('click', 'paths-hit', (e) => {
        const id = e.features?.[0]?.properties?.id;
        if (id) onPathClickRef.current?.(id);
      });
    }

    mapRef.current = map;
    return () => {
      popup.remove();
      ring.remove();
      snapRef.current = null;
      markersRef.current.forEach((m) => m.remove());
      markersRef.current = [];
      map.remove();
      mapRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // The shortcuts for reference (editing) or the overview, their joins and
  // loose ends, and (editing) the points the drawn shortcut can snap onto.
  useEffect(() => {
    const map = mapRef.current;
    if (!ready || !map) return;
    map.getSource('paths')?.setData(pathsGeoJson(paths));
    map.getSource('joints')?.setData(jointsGeoJson(paths));
    map.getSource('targets')?.setData({
      type: 'FeatureCollection',
      features: editable ? snapTargetsOf(paths).map((t) => pointFeature(t, { type: t.type })) : [],
    });
  }, [ready, paths, editable]);

  // The shortcut being drawn: its line, in its type's colour.
  useEffect(() => {
    const map = mapRef.current;
    if (!ready || !map) return;
    const list = points ?? [];
    map.getSource('edit')?.setData(
      list.length >= 2
        ? { type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: list.map((p) => [p.lng, p.lat]) } }
        : EMPTY,
    );
    map.setPaintProperty('edit-line', 'line-color', pathTypeOf(type).color);
  }, [ready, points, type]);

  // One numbered marker per point. Rebuilt when the number of points
  // changes; otherwise just moved (never the one being dragged).
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !editable) return;
    const list = points ?? [];
    const markers = markersRef.current;
    // A point on another shortcut's point is connected: drawn filled.
    const linkedTitle = (i, linked) =>
      `Point ${i + 1}${linked ? ' (joins another shortcut)' : ''}: drag to move, right-click to remove`;
    if (markers.length === list.length) {
      list.forEach((p, i) => {
        if (draggingRef.current !== i) markers[i].setLngLat([p.lng, p.lat]);
        const linked = sharedKeys.has(pointKey(p));
        const el = markers[i].getElement();
        el.classList.toggle('linked', linked);
        el.title = linkedTitle(i, linked);
      });
      return;
    }
    markers.forEach((m) => m.remove());
    markersRef.current = list.map((p, i) => {
      const el = document.createElement('div');
      const linked = sharedKeys.has(pointKey(p));
      el.className = `path-vertex${i === 0 ? ' start' : ''}${i === list.length - 1 && i > 0 ? ' end' : ''}${linked ? ' linked' : ''}`;
      el.textContent = String(i + 1);
      el.title = linkedTitle(i, linked);
      el.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        e.stopPropagation();
        touchedRef.current = true;
        onChangeRef.current?.((pointsRef.current ?? []).filter((_, j) => j !== i));
      });
      const marker = new mapboxgl.Marker({ element: el, draggable: true }).setLngLat([p.lng, p.lat]).addTo(map);
      // While dragging, the point jumps onto a point of another active
      // shortcut in reach (and the ring shows it); it's dropped there.
      const moveTo = () => {
        const raw = marker.getLngLat();
        const snap = snapRef.current?.findSnap(raw);
        if (snap) marker.setLngLat([snap.lng, snap.lat]);
        snapRef.current?.showRing(snap);
        const at = snap ? { lat: snap.lat, lng: snap.lng } : { lat: raw.lat, lng: raw.lng };
        onChangeRef.current?.((pointsRef.current ?? []).map((q, j) => (j === i ? at : q)));
      };
      marker.on('dragstart', () => {
        draggingRef.current = i;
        touchedRef.current = true;
      });
      marker.on('drag', moveTo);
      marker.on('dragend', () => {
        moveTo();
        snapRef.current?.showRing(null);
        draggingRef.current = null;
      });
      return marker;
    });
  }, [points, editable, sharedKeys]);

  // Grey dots for the locations.
  useEffect(() => {
    const map = mapRef.current;
    if (!map) return undefined;
    const markers = locations.filter(validLocation).map((o) => {
      const el = document.createElement('div');
      el.className = 'map-dot';
      el.title = o.name;
      return new mapboxgl.Marker({ element: el }).setLngLat([o.longitude, o.latitude]).addTo(map);
    });
    return () => markers.forEach((m) => m.remove());
  }, [locations]);

  // Frame the shortcut being edited (or every shortcut) once it's loaded,
  // unless the admin has already started drawing.
  useEffect(() => {
    const map = mapRef.current;
    if (!ready || !map || fittedRef.current || touchedRef.current) return;
    const b = editable ? ((points ?? []).length >= 2 ? boundsOf([points]) : null) : boundsOf(paths.map((p) => p.points));
    if (!b) return;
    fittedRef.current = true;
    map.fitBounds(b, { padding: 60, maxZoom: 18, duration: 0 });
  }, [ready, points, paths, editable]);

  function recenter() {
    const map = mapRef.current;
    if (!map) return;
    const b = editable ? ((points ?? []).length > 0 ? boundsOf([points]) : null) : boundsOf(paths.map((p) => p.points));
    if (b) map.fitBounds(b, { padding: 60, maxZoom: 18 });
    else map.flyTo({ center: [CAMPUS_CENTER.longitude, CAMPUS_CENTER.latitude], zoom: 16 });
  }

  if (!TOKEN) {
    return (
      <div className={`map-missing ${className}`}>
        <strong>Map unavailable</strong>
        <span>
          Add <code>VITE_MAPBOX_TOKEN</code> to your <code>.env</code> file to draw shortcuts on the map.
        </span>
      </div>
    );
  }

  const hasPoints = editable ? (points ?? []).length > 0 : paths.some((p) => p.points.length >= 2);
  return (
    <div className={`map-frame ${className}`}>
      <div ref={containerRef} className="map-canvas" />
      <button type="button" className="map-recenter" onClick={recenter}>
        {hasPoints ? (editable ? 'Go to shortcut' : 'Show all') : 'Campus'}
      </button>
    </div>
  );
}
