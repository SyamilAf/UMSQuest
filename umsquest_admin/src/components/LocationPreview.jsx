import { lazy, Suspense, useEffect, useState } from 'react';
import { categoryOf, closedNow, formatDay, imageSrc } from '../data/locationsData';
import { fetchPhotoImage } from '../data/locationPhotos';
import { hoursLines } from '../data/openingHours';
import { mapboxConfigured } from '../config/mapbox';
import { localize, localizeTags, msOf, text } from '../data/translations';
import { PREVIEW_MS_NOTE, PreviewLang } from './LangBits';

const MapPicker = lazy(() => import('./MapPicker'));

/**
 * How a location will look in the mobile app: the map with its marker, and
 * the information card players see when they tap it.
 * location: { name, category, description, fullDescription, address,
 *             openingHours, openingHoursLabel, extraHours, temporarilyClosed,
 *             closureNote, tags, latitude,
 *             longitude, status, ms }
 *   ms: its Bahasa Melayu (translations.ms shape), for the BM view.
 * gallery: [{ id, thumb, full?, caption, captionMs }] extra photos after the cover.
 */
export default function LocationPreview({ location: base, coverSrc, gallery = [], quests = [], onClose }) {
  const [lang, setLang] = useState('en');
  const [showMore, setShowMore] = useState(false);
  const bm = lang === 'ms';
  const location = bm
    ? { ...localize(base, ['name', 'description', 'fullDescription', 'address', 'closureNote']), tags: localizeTags(base.tags, base.ms?.tags) }
    : base;
  const [viewerIndex, setViewerIndex] = useState(null);
  useEffect(() => {
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        if (viewerIndex !== null) setViewerIndex(null);
        else onClose();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [onClose, viewerIndex]);

  const hours = hoursLines(base, bm ? base.ms : null);
  const closed = closedNow(base);
  const category = categoryOf(location.category);
  const hasPoint = Number.isFinite(location.latitude) && Number.isFinite(location.longitude);
  const cover = coverSrc ?? imageSrc(location.coverThumb);

  // Same order as the app: cover first, then the gallery. Without a cover,
  // the first gallery photo takes the cover's place.
  const photos = [
    ...(cover ? [{ key: 'cover', src: cover, caption: '' }] : []),
    ...gallery.map((g) => ({
      key: g.id,
      src: imageSrc(g.full ?? g.thumb),
      id: g.isNew ? null : g.id,
      caption: (bm && text(g.captionMs)) || g.caption,
    })),
  ];
  const hero = photos[0];
  const strip = photos.slice(1);

  return (
    <div className="modal-layer" role="dialog" aria-modal="true" aria-label="App preview">
      <button type="button" className="modal-backdrop" aria-label="Close preview" onClick={onClose} />
      <div className="preview-wrap">
        <div className="preview-head">
          <span>App preview</span>
          {location.status && location.status !== 'active' && (
            <span className="chip chip-warn">
              {location.status === 'draft' ? 'Draft: players won’t see this yet' : 'Inactive: hidden from players'}
            </span>
          )}
          <button type="button" className="drawer-close static" aria-label="Close" onClick={onClose}>
            ✕
          </button>
        </div>

        <PreviewLang lang={lang} onChange={setLang} />

        <div className="phone">
          <div className="phone-notch" />
          <div className="phone-map">
            {mapboxConfigured && hasPoint ? (
              <Suspense fallback={<div className="phone-map-fallback" />}>
                <MapPicker value={location} readOnly zoom={17} className="fill" />
              </Suspense>
            ) : (
              <div className="phone-map-fallback">
                <span className="phone-pin">📍</span>
              </div>
            )}
          </div>

          <div className="phone-sheet">
            <span className="sheet-handle" />
            {hero && (
              <button type="button" className="sheet-cover" onClick={() => setViewerIndex(0)}>
                <img src={hero.src} alt="" />
                {photos.length > 1 && <span className="sheet-photo-badge">📷 {photos.length}</span>}
              </button>
            )}
            {strip.length > 0 && (
              <div className="sheet-strip">
                {strip.slice(0, 4).map((p, i) => (
                  <button key={p.key} type="button" onClick={() => setViewerIndex(i + 1)}>
                    <img src={p.src} alt="" />
                    {i === 3 && strip.length > 4 && <span>+{strip.length - 4}</span>}
                  </button>
                ))}
              </div>
            )}
            <div className="sheet-body">
              <span className="sheet-cat">
                {category.icon} {category.label}
              </span>
              <h4>{location.name?.trim() || 'Location name'}</h4>
              {closed && <div className="sheet-closed">{closedText(location, bm)}</div>}
              {(hours.length > 0 || location.address) && (
                <div className="sheet-meta">
                  {hours.map((h) => (
                    <span key={h.label}>
                      🕒 {h.label && `${h.label}: `}
                      {h.hours}
                    </span>
                  ))}
                  {location.address && <span>📌 {location.address}</span>}
                </div>
              )}
              <p>{location.description?.trim() || 'Short description appears here.'}</p>
              {location.fullDescription?.trim() && (
                <>
                  {showMore && <p className="sheet-more">{location.fullDescription.trim()}</p>}
                  <button type="button" className="sheet-readmore" onClick={() => setShowMore((v) => !v)}>
                    {showMore ? 'Show less' : 'Read more'}
                  </button>
                </>
              )}
              {location.tags?.length > 0 && (
                <div className="sheet-tags">
                  {location.tags.map((t) => (
                    <span key={t}>{t}</span>
                  ))}
                </div>
              )}
              {quests.length > 0 && (
                <div className="sheet-quests">
                  <strong>Quests here</strong>
                  {quests.map((q) => (
                    <span key={q.id} className="sheet-quest">
                      <span>🚩 {(bm && text(msOf(q).name)) || q.name || 'Untitled quest'}</span>
                      {q.points != null && <em>+{q.points} ›</em>}
                    </span>
                  ))}
                </div>
              )}
              <span className={`sheet-explore ${closed ? 'closed' : ''}`}>
                {closed ? (bm ? 'Navigasi juga' : 'Navigate anyway') : 'Explore'}
              </span>
            </div>
          </div>
          {viewerIndex !== null && (
            <PhoneViewer photos={photos} index={viewerIndex} onIndex={setViewerIndex} onClose={() => setViewerIndex(null)} />
          )}
        </div>
        <p className="preview-note">
          {bm ? PREVIEW_MS_NOTE : "Matches the app's location card. Quests list only what each player can see."}
        </p>
      </div>
    </div>
  );
}

/** The app's closed notice (lib/widgets/closed_place_note.dart): "Closed for now: Roof repairs. Reopens 1 March 2027." */
function closedText(location, bm) {
  const head = bm ? 'Ditutup buat sementara' : 'Closed for now';
  const reason = location.closureNote?.trim() ?? '';
  const day = formatDay(location.reopensOn, { lang: bm ? 'ms' : 'en', long: true });
  const reopens = day ? (bm ? `Dibuka semula ${day}.` : `Reopens ${day}.`) : '';
  if (reason) return [`${head}: ${/[.!?]$/.test(reason) || !reopens ? reason : `${reason}.`}`, reopens].filter(Boolean).join(' ');
  if (reopens) return `${head}. ${reopens}`;
  return bm ? `${head} sehingga diberitahu kelak.` : `${head}, until further notice.`;
}

/** The app's full-screen photo viewer, inside the phone frame. */
function PhoneViewer({ photos, index, onIndex, onClose }) {
  const [sharp, setSharp] = useState({});
  const photo = photos[index];

  useEffect(() => {
    if (!photo?.id || sharp[photo.id] !== undefined) return;
    let cancelled = false;
    fetchPhotoImage(photo.id)
      .then((img) => !cancelled && setSharp((s) => ({ ...s, [photo.id]: img })))
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, [photo, sharp]);

  if (!photo) return null;
  const src = (photo.id && imageSrc(sharp[photo.id])) || photo.src;
  return (
    <div className="phone-viewer">
      <div className="phone-viewer-top">
        <button type="button" aria-label="Close" onClick={onClose}>
          ✕
        </button>
        <span>
          {index + 1} / {photos.length}
        </span>
        <i />
      </div>
      <div className="phone-viewer-stage">
        {index > 0 && (
          <button type="button" className="pv-nav prev" aria-label="Previous" onClick={() => onIndex(index - 1)}>
            ‹
          </button>
        )}
        <img src={src} alt="" />
        {index < photos.length - 1 && (
          <button type="button" className="pv-nav next" aria-label="Next" onClick={() => onIndex(index + 1)}>
            ›
          </button>
        )}
      </div>
      {photo.caption && <p className="phone-viewer-caption">{photo.caption}</p>}
      {photos.length > 1 && (
        <div className="phone-viewer-strip">
          {photos.map((p, i) => (
            <button key={p.key} type="button" className={i === index ? 'on' : ''} onClick={() => onIndex(i)}>
              <img src={p.src} alt="" />
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
