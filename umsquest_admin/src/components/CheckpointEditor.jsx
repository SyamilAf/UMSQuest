import { lazy, Suspense, useEffect, useState } from 'react';
import { BmRef } from './LangBits';

const MapPicker = lazy(() => import('./MapPicker'));

let nextId = 0;
export const newCheckpoint = () => ({ id: `cp_${Date.now().toString(36)}_${++nextId}`, name: '', nameMs: '', locationId: '', latitude: '', longitude: '' });

/** Map in a dialog, to place a custom checkpoint. */
function MapPickDialog({ value, others, onPick, onClose }) {
  const [point, setPoint] = useState(value);
  useEffect(() => {
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        onClose();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [onClose]);
  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label="Pick a point">
      <button type="button" className="modal-backdrop" aria-label="Cancel" onClick={onClose} />
      <div className="modal wide">
        <h3>Place the checkpoint</h3>
        <Suspense fallback={<div className="map-frame" />}>
          <MapPicker value={point} onChange={setPoint} others={others} />
        </Suspense>
        <div className="modal-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Cancel
          </button>
          <button type="button" className="btn btn-primary" disabled={!point} onClick={() => onPick(point)}>
            Use this point
          </button>
        </div>
      </div>
    </div>
  );
}

/**
 * Exploration checkpoints. Each one is a location from Location Management
 * or a custom point on the map.
 * lang 'ms': only the Malay names, with the English above each (the order,
 * places and points are set on the English tab).
 */
export default function CheckpointEditor({ checkpoints, onChange, locations, error, lang = 'en' }) {
  const [picking, setPicking] = useState(null); // index being placed on the map

  const update = (i, patch) => onChange(checkpoints.map((c, j) => (j === i ? { ...c, ...patch } : c)));

  if (lang === 'ms') {
    return (
      <div className="bm-list">
        {checkpoints.map((c, i) => {
          const loc = c.locationId ? locations.find((l) => l.id === c.locationId) : null;
          const auto = loc?.ms?.name?.trim() ?? '';
          return (
            <div key={c.id} className="bm-item">
              <span className="bm-item-head">
                <span className="cp-num">{i + 1}</span>
                {loc ? 'At a location' : 'Custom point'}
              </span>
              <BmRef text={c.name || loc?.name} empty="No name yet" />
              <input
                value={c.nameMs ?? ''}
                onChange={(e) => update(i, { nameMs: e.target.value })}
                maxLength={60}
                aria-label={`Malay name for checkpoint ${i + 1}`}
                placeholder={auto ? `${auto} (the location’s Malay name)` : 'Nama titik semak dalam Bahasa Melayu'}
              />
              {loc && !auto && !c.nameMs?.trim() && (
                <small className="form-hint inline">Or give “{loc.name}” a Malay name in Location Management, and it’s used here.</small>
              )}
            </div>
          );
        })}
        {checkpoints.length === 0 && <p className="form-hint">No checkpoints yet. Add them on the English tab.</p>}
      </div>
    );
  }
  const move = (from, to) => {
    if (to < 0 || to >= checkpoints.length) return;
    const next = [...checkpoints];
    const [m] = next.splice(from, 1);
    next.splice(to, 0, m);
    onChange(next);
  };
  const others = locations.filter((l) => l.latitude != null);

  return (
    <div className="cp-editor">
      <ol className="cp-rows">
        {checkpoints.map((c, i) => {
          const custom = !c.locationId;
          const hasPoint = c.latitude !== '' && c.latitude != null && c.longitude !== '' && c.longitude != null;
          return (
            <li key={c.id} className="cp-row">
              <span className="cp-num">{i + 1}</span>
              <div className="cp-fields">
                <select
                  className="select full"
                  value={c.locationId || ''}
                  onChange={(e) => {
                    const loc = locations.find((l) => l.id === e.target.value);
                    update(i, loc ? { locationId: loc.id, name: loc.name } : { locationId: '', name: c.name });
                  }}
                >
                  <option value="">Custom point on the map</option>
                  {locations.map((l) => (
                    <option key={l.id} value={l.id}>
                      {l.name}
                      {l.status !== 'active' ? ` (${l.status})` : ''}
                    </option>
                  ))}
                </select>
                {custom && (
                  <div className="cp-custom">
                    <input
                      value={c.name}
                      onChange={(e) => update(i, { name: e.target.value })}
                      placeholder="Checkpoint name, e.g. Lake viewpoint"
                      maxLength={60}
                    />
                    <button type="button" className={`btn ${hasPoint ? 'btn-ghost' : 'btn-primary'}`} onClick={() => setPicking(i)}>
                      {hasPoint ? `📍 ${Number(c.latitude).toFixed(4)}, ${Number(c.longitude).toFixed(4)}` : 'Place on map'}
                    </button>
                  </div>
                )}
              </div>
              <div className="cp-actions">
                <button type="button" aria-label="Move up" onClick={() => move(i, i - 1)} disabled={i === 0}>
                  ↑
                </button>
                <button type="button" aria-label="Move down" onClick={() => move(i, i + 1)} disabled={i === checkpoints.length - 1}>
                  ↓
                </button>
                <button type="button" aria-label="Remove checkpoint" className="danger" onClick={() => onChange(checkpoints.filter((_, j) => j !== i))}>
                  ✕
                </button>
              </div>
            </li>
          );
        })}
      </ol>
      {checkpoints.length < 15 && (
        <button type="button" className="btn btn-ghost add-row" onClick={() => onChange([...checkpoints, newCheckpoint()])}>
          ＋ Add checkpoint
        </button>
      )}
      {error && <small className="field-error">{error}</small>}

      {picking !== null && (
        <MapPickDialog
          value={
            checkpoints[picking]?.latitude !== ''
              ? { latitude: Number(checkpoints[picking].latitude), longitude: Number(checkpoints[picking].longitude) }
              : null
          }
          others={others}
          onClose={() => setPicking(null)}
          onPick={(p) => {
            update(picking, { latitude: Number(p.latitude.toFixed(7)), longitude: Number(p.longitude.toFixed(7)) });
            setPicking(null);
          }}
        />
      )}
    </div>
  );
}
