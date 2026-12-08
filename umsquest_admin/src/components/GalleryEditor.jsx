import { useRef, useState } from 'react';
import { GALLERY_MAX } from '../data/locationPhotos';
import { imageSrc } from '../data/locationsData';
import { compressCoverImage } from '../utils/image';
import { BmRef } from './LangBits';

let tempId = 0;

/**
 * Extra photos for a location, shown after the cover in the app.
 * items: [{ id, isNew, thumb, full?, caption, captionMs }] in display order.
 * lang 'ms': the captions are edited in Bahasa Melayu (English shown above).
 */
export default function GalleryEditor({ items, onChange, disabled, lang = 'en' }) {
  const fileRef = useRef(null);
  const [progress, setProgress] = useState('');
  const [error, setError] = useState('');
  const [dragIndex, setDragIndex] = useState(null);
  const [overIndex, setOverIndex] = useState(null);

  const room = GALLERY_MAX - items.length;
  const busy = Boolean(progress);

  async function addFiles(fileList) {
    const files = [...fileList].filter((f) => f.type.startsWith('image/'));
    if (!files.length) return;
    setError('');
    const accepted = files.slice(0, room);
    const added = [];
    try {
      for (let i = 0; i < accepted.length; i++) {
        setProgress(`Optimising ${i + 1} of ${accepted.length}…`);
        const { full, thumb } = await compressCoverImage(accepted[i]);
        added.push({ id: `new-${++tempId}`, isNew: true, full, thumb, caption: '' });
      }
    } catch (err) {
      setError(err.message);
    } finally {
      setProgress('');
      if (fileRef.current) fileRef.current.value = '';
    }
    if (added.length) onChange([...items, ...added]);
    if (files.length > accepted.length) {
      setError(`Only ${GALLERY_MAX} gallery photos are allowed, so ${files.length - accepted.length} ${files.length - accepted.length === 1 ? 'was' : 'were'} skipped.`);
    }
  }

  function move(from, to) {
    if (to < 0 || to >= items.length || from === to) return;
    const next = [...items];
    const [moved] = next.splice(from, 1);
    next.splice(to, 0, moved);
    onChange(next);
  }

  const update = (index, patch) => onChange(items.map((it, i) => (i === index ? { ...it, ...patch } : it)));
  const remove = (index) => onChange(items.filter((_, i) => i !== index));

  return (
    <div
      className={`gallery-editor ${overIndex === 'files' ? 'drop-active' : ''}`}
      onDragOver={(e) => {
        if (e.dataTransfer.types.includes('Files')) {
          e.preventDefault();
          setOverIndex('files');
        }
      }}
      onDragLeave={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget)) setOverIndex(null);
      }}
      onDrop={(e) => {
        if (e.dataTransfer.files?.length) {
          e.preventDefault();
          setOverIndex(null);
          if (room > 0 && !disabled) addFiles(e.dataTransfer.files);
        }
      }}
    >
      <input
        ref={fileRef}
        type="file"
        accept="image/jpeg,image/png,image/webp"
        multiple
        hidden
        onChange={(e) => addFiles(e.target.files ?? [])}
      />

      {items.length > 0 && (
        <ol className="gallery-grid">
          {items.map((item, index) => (
            <li
              key={item.id}
              className={`gallery-tile ${dragIndex === index ? 'dragging' : ''} ${overIndex === index ? 'drop-target' : ''}`}
              draggable={!disabled}
              onDragStart={(e) => {
                setDragIndex(index);
                e.dataTransfer.effectAllowed = 'move';
              }}
              onDragOver={(e) => {
                if (dragIndex === null) return;
                e.preventDefault();
                setOverIndex(index);
              }}
              onDrop={(e) => {
                if (dragIndex === null) return;
                e.preventDefault();
                e.stopPropagation();
                move(dragIndex, index);
                setDragIndex(null);
                setOverIndex(null);
              }}
              onDragEnd={() => {
                setDragIndex(null);
                setOverIndex(null);
              }}
            >
              <div className="gallery-thumb">
                <img src={imageSrc(item.thumb)} alt="" draggable={false} />
                <span className="gallery-order">{index + 1}</span>
                <button
                  type="button"
                  className="gallery-remove"
                  aria-label="Remove photo"
                  onClick={() => remove(index)}
                  disabled={disabled}
                >
                  ✕
                </button>
                <span className="gallery-move">
                  <button type="button" aria-label="Move earlier" onClick={() => move(index, index - 1)} disabled={disabled || index === 0}>
                    ‹
                  </button>
                  <button
                    type="button"
                    aria-label="Move later"
                    onClick={() => move(index, index + 1)}
                    disabled={disabled || index === items.length - 1}
                  >
                    ›
                  </button>
                </span>
              </div>
              {lang === 'ms' ? (
                <>
                  <BmRef text={item.caption} empty="No caption" compact />
                  <input
                    className="gallery-caption"
                    value={item.captionMs ?? ''}
                    maxLength={80}
                    placeholder="Kapsyen (pilihan)"
                    aria-label={`Malay caption for photo ${index + 1}`}
                    onChange={(e) => update(index, { captionMs: e.target.value })}
                    disabled={disabled}
                  />
                </>
              ) : (
                <input
                  className="gallery-caption"
                  value={item.caption}
                  maxLength={80}
                  placeholder="Caption (optional)"
                  onChange={(e) => update(index, { caption: e.target.value })}
                  disabled={disabled}
                />
              )}
            </li>
          ))}
        </ol>
      )}

      {room > 0 ? (
        <button
          type="button"
          className={`dropzone ${items.length ? 'compact' : ''} ${busy ? 'busy' : ''}`}
          onClick={() => fileRef.current?.click()}
          disabled={disabled || busy}
        >
          <span className="dropzone-icon">📷</span>
          <strong>{busy ? progress : items.length ? 'Add more photos' : 'Add photos'}</strong>
          <span>
            {items.length}/{GALLERY_MAX} · select several at once, or drag & drop
          </span>
        </button>
      ) : (
        <p className="form-hint">The gallery is full ({GALLERY_MAX} photos). Remove one to add another.</p>
      )}
      {items.length > 1 && <p className="form-hint">Drag photos (or use ‹ ›) to change their order.</p>}
      {error && <small className="field-error">{error}</small>}
    </div>
  );
}
