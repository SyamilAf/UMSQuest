import { useEffect, useState } from 'react';
import { imageSrc } from '../data/locationsData';

/**
 * Full-screen photo viewer (cover + gallery).
 * photos: [{ key, thumb, caption, loadFull: () => Promise<base64|null> }]
 */
export default function PhotoViewer({ photos, startIndex = 0, title, onClose }) {
  const [index, setIndex] = useState(startIndex);
  const [full, setFull] = useState({}); // key -> base64

  const current = photos[index];

  useEffect(() => {
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        onClose();
      } else if (e.key === 'ArrowRight') setIndex((i) => Math.min(i + 1, photos.length - 1));
      else if (e.key === 'ArrowLeft') setIndex((i) => Math.max(i - 1, 0));
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [photos.length, onClose]);

  // Load the sharp image for the current photo (and the next one, so swiping feels instant).
  useEffect(() => {
    let cancelled = false;
    for (const p of [photos[index], photos[index + 1]]) {
      if (!p || full[p.key] !== undefined || !p.loadFull) continue;
      p.loadFull()
        .then((img) => !cancelled && setFull((f) => ({ ...f, [p.key]: img ?? null })))
        .catch(() => !cancelled && setFull((f) => ({ ...f, [p.key]: null })));
    }
    return () => {
      cancelled = true;
    };
  }, [index, photos]); // eslint-disable-line react-hooks/exhaustive-deps

  if (!current) return null;
  const src = imageSrc(full[current.key]) ?? imageSrc(current.thumb);

  return (
    <div className="viewer" role="dialog" aria-modal="true" aria-label="Photos">
      <div className="viewer-top">
        <span className="viewer-title">{title}</span>
        <span className="viewer-count">
          {index + 1} / {photos.length}
        </span>
        <button type="button" className="viewer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>
      </div>

      <div className="viewer-stage" onClick={(e) => e.target === e.currentTarget && onClose()}>
        {index > 0 && (
          <button type="button" className="viewer-nav prev" aria-label="Previous photo" onClick={() => setIndex(index - 1)}>
            ‹
          </button>
        )}
        <img key={current.key} src={src} alt={current.caption || ''} className={full[current.key] ? 'sharp' : 'soft'} />
        {index < photos.length - 1 && (
          <button type="button" className="viewer-nav next" aria-label="Next photo" onClick={() => setIndex(index + 1)}>
            ›
          </button>
        )}
      </div>

      <div className="viewer-bottom">
        {current.caption && <p className="viewer-caption">{current.caption}</p>}
        {photos.length > 1 && (
          <div className="viewer-strip">
            {photos.map((p, i) => (
              <button
                key={p.key}
                type="button"
                className={i === index ? 'on' : ''}
                aria-label={`Photo ${i + 1}`}
                onClick={() => setIndex(i)}
              >
                <img src={imageSrc(p.thumb)} alt="" />
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
