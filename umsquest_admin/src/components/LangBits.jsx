// Bahasa Melayu editing: the form's language switch, the English text shown
// as a reference while typing the Malay, the "BM missing" tag and the App
// preview's EN / BM toggle. See data/translations.js for how it is stored.

/**
 * "English | Bahasa Melayu" above a form. Only the text fields change
 * language; points, places, pictures and other settings are shared.
 * missing: how many main texts have no Malay yet (shown on the BM tab).
 * hint: { en, ms } to replace the hint next to the switch.
 */
export function LangSwitch({ lang, onChange, missing = 0, hint }) {
  return (
    <div className="lang-bar">
      <div className="segmented" role="tablist" aria-label="Language of the text fields">
        <button type="button" role="tab" aria-selected={lang === 'en'} className={lang === 'en' ? 'on' : ''} onClick={() => onChange('en')}>
          English
        </button>
        <button type="button" role="tab" aria-selected={lang === 'ms'} className={lang === 'ms' ? 'on' : ''} onClick={() => onChange('ms')}>
          Bahasa Melayu
          {missing > 0 && (
            <i className="lang-count" title={`${missing} to translate`}>
              {missing}
            </i>
          )}
        </button>
      </div>
      <span className="lang-bar-hint">
        {lang === 'ms'
          ? hint?.ms ?? 'Optional. Anything left empty shows in English in the app. Other settings are shared by both languages.'
          : hint?.en ?? 'The text fields have a Malay version on the Bahasa Melayu tab.'}
      </span>
    </div>
  );
}

/** The English text, greyed, above its Malay field. */
export function BmRef({ text, empty = 'No English text yet', compact = false }) {
  const t = typeof text === 'string' ? text.trim() : '';
  return (
    <span className={`bm-ref ${t ? '' : 'empty'} ${compact ? 'compact' : ''}`}>
      <b>EN</b>
      {t || empty}
    </span>
  );
}

/** Small tag on list rows whose name or description has no Malay yet. */
export function BmMissingChip({ title = 'The name or description has no Bahasa Melayu yet' }) {
  return (
    <span className="chip chip-muted" title={title}>
      BM missing
    </span>
  );
}

/** EN / BM toggle under the App preview's header (light: on a white panel). */
export function PreviewLang({ lang, onChange, light = false }) {
  return (
    <div className="preview-lang">
      <div className={`segmented ${light ? '' : 'dark'}`} role="tablist" aria-label="Preview language">
        <button type="button" role="tab" aria-selected={lang === 'en'} className={lang === 'en' ? 'on' : ''} onClick={() => onChange('en')}>
          EN
        </button>
        <button type="button" role="tab" aria-selected={lang === 'ms'} className={lang === 'ms' ? 'on' : ''} onClick={() => onChange('ms')}>
          BM
        </button>
      </div>
    </div>
  );
}

/** The App preview's note in Bahasa Melayu mode. */
export const PREVIEW_MS_NOTE = 'Bahasa Melayu: English shows wherever there is no Malay. The app’s own labels follow its language setting.';
