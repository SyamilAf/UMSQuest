import { lazy, Suspense, useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import ConfirmDialog from './ConfirmDialog';
import LocationPreview from './LocationPreview';
import PhotoViewer from './PhotoViewer';
import { ClosedChip, LocationStatusChip, QuestMiniList, TourChips } from './LocationBits';
import { TOUR_INTEREST_LABEL, TOUR_PRIORITY_LABEL, categoryOf, closedNow, formatDay, imageSrc, useLocationImage } from '../data/locationsData';
import { deleteLocation, setLocationStatus } from '../data/locationActions';
import { fetchPhotoImage, useLocationPhotos } from '../data/locationPhotos';
import { hoursLines } from '../data/openingHours';
import { mapboxConfigured } from '../config/mapbox';

const MapPicker = lazy(() => import('./MapPicker'));

const dateTime = (d) =>
  d
    ? d.toLocaleString('en-MY', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' })
    : '—';

function CopyButton({ text }) {
  const [copied, setCopied] = useState(false);
  return (
    <button
      type="button"
      className="copy-btn"
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(text);
          setCopied(true);
          setTimeout(() => setCopied(false), 1500);
        } catch {
          /* clipboard blocked */
        }
      }}
    >
      {copied ? 'Copied' : 'Copy'}
    </button>
  );
}

export default function LocationDetailDrawer({ locationId, location, loading, linkedQuests, allLocations, tours = [], onClose, onToast }) {
  const navigate = useNavigate();
  const { user: admin } = useAuth();
  const [confirm, setConfirm] = useState(null); // 'deactivate' | 'activate' | 'publish' | 'delete'
  const [previewOpen, setPreviewOpen] = useState(false);
  const cover = useLocationImage(location?.id, location?.hasCoverImage);
  const gallery = useLocationPhotos(location?.id);
  const [viewerIndex, setViewerIndex] = useState(null);

  useEffect(() => {
    const onKey = (e) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose]);

  const others = useMemo(
    () => allLocations.filter((l) => l.id !== locationId && l.latitude != null),
    [allLocations, locationId],
  );

  const coverSrc = imageSrc(cover.image) ?? imageSrc(location?.coverThumb);

  // Cover first, then the gallery: the same order players see.
  const viewerPhotos = useMemo(() => {
    const list = [];
    if (location?.hasCoverImage || location?.coverThumb) {
      list.push({ key: 'cover', thumb: location.coverThumb ?? cover.image, caption: 'Cover photo', loadFull: async () => cover.image });
    }
    for (const p of gallery.photos) list.push({ key: p.id, thumb: p.thumb, caption: p.caption, loadFull: () => fetchPhotoImage(p.id) });
    return list;
  }, [location?.hasCoverImage, location?.coverThumb, cover.image, gallery.photos]);
  const galleryOffset = viewerPhotos[0]?.key === 'cover' ? 1 : 0;
  const category = location ? categoryOf(location.category) : null;
  const coords =
    location && location.latitude != null ? `${location.latitude.toFixed(6)}, ${location.longitude.toFixed(6)}` : null;

  async function changeStatus(status, message) {
    await setLocationStatus(location.id, status, admin?.uid ?? null);
    setConfirm(null);
    onToast(message);
  }

  async function runDelete() {
    await deleteLocation(location.id);
    setConfirm(null);
    onToast('Location deleted');
    onClose();
  }

  const questsLink = `/quests?location=${encodeURIComponent(locationId)}`;
  const inTours = tours.filter((t) => t.stopIds.includes(locationId) || t.startLocationId === locationId || t.endLocationId === locationId);

  return (
    <div className="drawer-layer" role="dialog" aria-modal="true" aria-label="Location details">
      <button type="button" className="drawer-backdrop" aria-label="Close" onClick={onClose} />
      <aside className="drawer">
        <button type="button" className="drawer-close" aria-label="Close" onClick={onClose}>
          ✕
        </button>

        {!location ? (
          <div className="drawer-body">
            <p className="empty">{loading ? 'Loading…' : 'This location could not be found.'}</p>
          </div>
        ) : (
          <>
            <div className="loc-cover">
              {coverSrc ? (
                <button type="button" className="loc-cover-btn" onClick={() => setViewerIndex(0)} aria-label="View photos">
                  <img src={coverSrc} alt="" />
                  {viewerPhotos.length > 1 && <span className="photo-badge">📷 {viewerPhotos.length} photos</span>}
                </button>
              ) : (
                <span aria-hidden>{category.icon}</span>
              )}
            </div>
            <div className="drawer-body">
              <header>
                <h2 className="loc-title">{location.name}</h2>
                <div className="drawer-chips">
                  <span className="chip chip-muted">
                    {category.icon} {category.label}
                  </span>
                  <LocationStatusChip status={location.status} />
                  <ClosedChip location={location} />
                  <TourChips location={location} />
                </div>
              </header>

              <div className="drawer-actions">
                <Link to={`/locations/${location.id}/edit`} className="btn btn-primary">
                  Edit
                </Link>
                <button type="button" className="btn btn-ghost" onClick={() => setPreviewOpen(true)}>
                  Preview
                </button>
                {location.status === 'active' && (
                  <Link to={`/notifications/new?location=${location.id}`} className="btn btn-ghost" title="Send players a notification about this location">
                    📢 Announce
                  </Link>
                )}
                {location.status === 'draft' && (
                  <button type="button" className="btn btn-ghost" onClick={() => setConfirm('publish')}>
                    Publish
                  </button>
                )}
                {location.status === 'active' && (
                  <button type="button" className="btn btn-danger-outline" onClick={() => setConfirm('deactivate')}>
                    Deactivate
                  </button>
                )}
                {location.status === 'inactive' && (
                  <button type="button" className="btn btn-ghost" onClick={() => setConfirm('activate')}>
                    Activate
                  </button>
                )}
                <button type="button" className="btn btn-ghost-danger" onClick={() => setConfirm('delete')}>
                  Delete
                </button>
              </div>

              {(location.description || location.fullDescription) && (
                <section className="drawer-section">
                  {location.description && <p className="loc-short">{location.description}</p>}
                  {location.fullDescription && <p className="loc-full">{location.fullDescription}</p>}
                </section>
              )}

              {gallery.photos.length > 0 && (
                <section className="drawer-section">
                  <div className="drawer-section-head">
                    <h4>Photo gallery</h4>
                    <span className="pill small">{gallery.photos.length}</span>
                  </div>
                  <div className="drawer-gallery">
                    {gallery.photos.map((p, i) => (
                      <button key={p.id} type="button" onClick={() => setViewerIndex(i + galleryOffset)} title={p.caption || undefined}>
                        <img src={imageSrc(p.thumb)} alt={p.caption || ''} />
                      </button>
                    ))}
                  </div>
                </section>
              )}

              {mapboxConfigured && location.latitude != null && (
                <Suspense fallback={<div className="map-frame small" />}>
                  <MapPicker value={location} others={others} readOnly className="small" />
                </Suspense>
              )}

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Details</h4>
                </div>
                <dl className="info-grid">
                  <dt>Coordinates</dt>
                  <dd className="mono">
                    <span>{coords ?? '—'}</span>
                    {coords && <CopyButton text={coords} />}
                  </dd>
                  <dt>Address / area</dt>
                  <dd>{location.address || '—'}</dd>
                  {closedNow(location) && (
                    <>
                      <dt>Closed for now</dt>
                      <dd>
                        {location.closureNote || (location.reopensOn ? '' : 'Until further notice')}
                        {location.reopensOn && <span className="hours-line">Reopens {formatDay(location.reopensOn, { long: true })}</span>}
                      </dd>
                    </>
                  )}
                  <dt>Opening hours</dt>
                  <dd>
                    {hoursLines(location).map((h) => (
                      <span key={h.label} className="hours-line">
                        {h.label && <b>{h.label}</b>}
                        {h.hours}
                      </span>
                    ))}
                    {hoursLines(location).length === 0 && '—'}
                  </dd>
                  <dt>Tags</dt>
                  <dd>
                    {location.tags.length ? (
                      <span className="tag-list">
                        {location.tags.map((t) => (
                          <span key={t} className="chip chip-tag">
                            {t}
                          </span>
                        ))}
                      </span>
                    ) : (
                      '—'
                    )}
                  </dd>
                  <dt>Location ID</dt>
                  <dd className="mono">
                    <span>{location.id}</span>
                    <CopyButton text={location.id} />
                  </dd>
                  <dt>Created</dt>
                  <dd>{dateTime(location.createdAt)}</dd>
                  <dt>Last updated</dt>
                  <dd>{dateTime(location.updatedAt)}</dd>
                </dl>
                {coords && (
                  <a
                    className="link-btn"
                    href={`https://www.google.com/maps?q=${location.latitude},${location.longitude}`}
                    target="_blank"
                    rel="noreferrer"
                  >
                    Open in Google Maps ↗
                  </a>
                )}
              </section>

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Visitor tours</h4>
                </div>
                <dl className="info-grid">
                  <dt>Tour stop</dt>
                  <dd>{location.touristHighlight ? `Yes · ${TOUR_PRIORITY_LABEL[location.tourPriority]}` : 'No'}</dd>
                  {location.touristHighlight && (
                    <>
                      <dt>Visit time</dt>
                      <dd>{location.visitMinutes ? `${location.visitMinutes} min` : '—'}</dd>
                      <dt>Interests</dt>
                      <dd>
                        {location.interests.length ? (
                          <span className="tag-list">
                            {location.interests.map((k) => (
                              <span key={k} className="chip chip-tag">
                                {TOUR_INTEREST_LABEL[k]}
                              </span>
                            ))}
                          </span>
                        ) : (
                          'None chosen'
                        )}
                      </dd>
                    </>
                  )}
                  <dt>Tour start</dt>
                  <dd>{location.isEntryPoint ? 'Yes, tours can begin here' : 'No'}</dd>
                  <dt>Curated tours</dt>
                  <dd>
                    {inTours.length ? (
                      <span className="tag-list">
                        {inTours.map((t) => (
                          <Link key={t.id} to={`/tours/${t.id}/edit`} className="chip chip-tour" title={t.active ? 'Active' : 'Off'}>
                            {t.name}
                            {!t.active && ' (off)'}
                          </Link>
                        ))}
                      </span>
                    ) : (
                      'None'
                    )}
                  </dd>
                </dl>
                {!location.touristHighlight && !location.isEntryPoint && (
                  <Link to={`/locations/${location.id}/edit`} className="link-btn">
                    Add it to visitor tours in Edit →
                  </Link>
                )}
              </section>

              <section className="drawer-section">
                <div className="drawer-section-head">
                  <h4>Quests at this location</h4>
                  <span className="pill small">{linkedQuests.length}</span>
                </div>
                <QuestMiniList quests={linkedQuests} emptyText="No quests use this location yet." />
                <button
                  type="button"
                  className="link-btn"
                  onClick={() => navigate(linkedQuests.length ? questsLink : `/quests/new?location=${encodeURIComponent(locationId)}`)}
                >
                  {linkedQuests.length ? 'Manage these in Quest Management →' : 'Create one in Quest Management →'}
                </button>
              </section>
            </div>
          </>
        )}
      </aside>

      {previewOpen && location && (
        <LocationPreview
          location={location}
          coverSrc={coverSrc}
          gallery={gallery.photos}
          quests={linkedQuests}
          onClose={() => setPreviewOpen(false)}
        />
      )}

      {viewerIndex !== null && viewerPhotos.length > 0 && (
        <PhotoViewer photos={viewerPhotos} startIndex={viewerIndex} title={location.name} onClose={() => setViewerIndex(null)} />
      )}

      {confirm === 'publish' && (
        <ConfirmDialog
          title={`Publish ${location.name}?`}
          message="It will appear on the app's map for every player and can be used for new quests."
          confirmLabel="Publish"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Location published')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'activate' && (
        <ConfirmDialog
          title={`Activate ${location.name}?`}
          message="It will appear on the app's map again and can be used for new quests."
          confirmLabel="Activate"
          tone="primary"
          onConfirm={() => changeStatus('active', 'Location activated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'deactivate' && (
        <ConfirmDialog
          title={`Deactivate ${location.name}?`}
          message={`It will be hidden from the app's map and can't be picked for new quests.${
            linkedQuests.length
              ? ` The ${linkedQuests.length === 1 ? 'quest' : `${linkedQuests.length} quests`} already using it stay as they are.`
              : ''
          } Players' completed quests and points are not affected.`}
          confirmLabel="Deactivate"
          tone="danger"
          onConfirm={() => changeStatus('inactive', 'Location deactivated')}
          onCancel={() => setConfirm(null)}
        />
      )}
      {confirm === 'delete' && (
        <ConfirmDialog
          title={`Delete ${location.name}?`}
          message={
            (linkedQuests.length
              ? `${linkedQuests.length === 1 ? '1 quest uses' : `${linkedQuests.length} quests use`} this location. Quests keep their own map position, so they'll keep working, but they won't be linked here any more. If the place is only closed for now, deactivate it instead. This can't be undone.`
              : 'The location and its photo will be permanently removed. If the place is only closed for now, deactivate it instead. This can’t be undone.'
            ) + (inTours.length ? ` It's also taken out of ${inTours.length === 1 ? '1 curated tour' : `${inTours.length} curated tours`}.` : '')
          }
          confirmLabel="Delete location"
          tone="danger"
          onConfirm={runDelete}
          onCancel={() => setConfirm(null)}
        />
      )}
    </div>
  );
}
