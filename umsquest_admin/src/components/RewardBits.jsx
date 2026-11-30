import { useEffect, useRef, useState } from 'react';
import { REWARD_STATUS_LABEL, certFontCss, rewardThumbSrc, rewardTypeOf } from '../data/rewardsData';

export function RewardStatusChip({ status }) {
  const cls = status === 'active' ? 'chip-ok' : status === 'draft' ? 'chip-warn' : 'chip-muted';
  return <span className={`chip ${cls}`}>{REWARD_STATUS_LABEL[status] ?? status}</span>;
}

export function RewardTypeLabel({ type }) {
  const t = rewardTypeOf(type);
  return (
    <>
      {t.icon} {t.label}
    </>
  );
}

/** Reward image (or certificate/frame) thumbnail, or the type icon. */
export function RewardThumb({ reward, size = 72, src }) {
  const image = src ?? rewardThumbSrc(reward);
  return (
    <span
      className={`loc-thumb reward-thumb ${reward.rewardType === 'profile_frame' ? 'checker' : ''}`}
      style={{ width: size, height: size, fontSize: Math.round(size * 0.42) }}
    >
      {image ? <img src={image} alt="" /> : <span aria-hidden>{rewardTypeOf(reward.rewardType).icon}</span>}
    </span>
  );
}

function useWidth(ref) {
  const [width, setWidth] = useState(0);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const ro = new ResizeObserver(([entry]) => setWidth(entry.contentRect.width));
    ro.observe(el);
    return () => ro.disconnect();
  }, [ref]);
  return width;
}

export const certificateDate = (d = new Date()) =>
  d.toLocaleDateString('en-MY', { day: 'numeric', month: 'long', year: 'numeric' });

/**
 * The certificate exactly as the app draws it: the uploaded design with the
 * player's name (and date) centred on the saved points. Sizes scale with the
 * width, so it matches at any size. With `onMove`, the texts can be dragged.
 */
export function CertificateCanvas({ src, width: imgW, height: imgH, config, name, date, onMove, selected, onSelect }) {
  const ref = useRef(null);
  const width = useWidth(ref);
  const dragging = useRef(null);

  function pointFrom(e) {
    const rect = ref.current.getBoundingClientRect();
    const x = Math.min(1, Math.max(0, (e.clientX - rect.left) / rect.width));
    const y = Math.min(1, Math.max(0, (e.clientY - rect.top) / rect.height));
    return { x: Math.round(x * 1000) / 1000, y: Math.round(y * 1000) / 1000 };
  }

  const handlers = (field) =>
    onMove
      ? {
          onPointerDown: (e) => {
            e.preventDefault();
            e.currentTarget.setPointerCapture(e.pointerId);
            dragging.current = field;
            onSelect?.(field);
          },
          onPointerMove: (e) => {
            if (dragging.current !== field) return;
            const p = pointFrom(e);
            onMove(field, p.x, p.y);
          },
          onPointerUp: () => {
            dragging.current = null;
          },
        }
      : {};

  const text = (field, value, size, color, font, bold) => (
    <span
      className={`cert-text ${onMove ? 'movable' : ''} ${selected === field ? 'on' : ''}`}
      style={{
        left: `${config[`${field}X`] * 100}%`,
        top: `${config[`${field}Y`] * 100}%`,
        fontSize: `${Math.max(6, size * width)}px`,
        color,
        fontFamily: certFontCss(font),
        fontWeight: bold ? 700 : 400,
      }}
      {...handlers(field)}
    >
      {value}
    </span>
  );

  return (
    <div
      ref={ref}
      className="cert-canvas"
      style={{ aspectRatio: imgW && imgH ? `${imgW} / ${imgH}` : '1.414 / 1' }}
      onClick={(e) => {
        if (!onMove || e.target !== e.currentTarget.querySelector('img')) return;
        // Clicking empty space moves the selected text there.
        const p = pointFrom(e);
        if (selected) onMove(selected, p.x, p.y);
      }}
    >
      {src ? <img src={src} alt="" draggable={false} /> : <span className="cert-empty">Certificate design</span>}
      {width > 0 && (
        <>
          {text('name', name, config.nameSize, config.nameColor, config.nameFont, config.nameBold)}
          {config.showDate && text('date', date, config.dateSize, config.dateColor, config.nameFont, false)}
        </>
      )}
    </div>
  );
}

/** A sample profile photo inside the frame, as the app shows it. */
export function FramedAvatar({ frameSrc, photoScale = 0.78, size = 160, initials = 'NA' }) {
  const inner = Math.round(size * photoScale);
  return (
    <span className="framed-avatar" style={{ width: size, height: size }}>
      <span className="framed-photo" style={{ width: inner, height: inner, fontSize: Math.round(inner * 0.36) }}>
        {initials}
      </span>
      {frameSrc && <img src={frameSrc} alt="" />}
    </span>
  );
}

/** A small phone home screen in the theme's colours. */
export function ThemeMock({ theme, compact = false }) {
  return (
    <div className={`theme-mock ${compact ? 'compact' : ''}`}>
      <div className="theme-mock-head" style={{ background: `linear-gradient(135deg, ${theme.headerStart}, ${theme.headerEnd})` }}>
        <span className="theme-mock-hello">Hello, Aisyah</span>
        <strong>1,240 pts</strong>
        <span className="theme-mock-bar">
          <i style={{ width: '62%' }} />
        </span>
      </div>
      <div className="theme-mock-body">
        <div className="theme-mock-card">
          <span className="theme-mock-tile" style={{ background: theme.headerStart }} />
          <span className="theme-mock-lines">
            <b />
            <i />
          </span>
          <span className="theme-mock-go" style={{ background: theme.primary }}>
            Go
          </span>
        </div>
        <div className="theme-mock-card">
          <span className="theme-mock-tile" style={{ background: theme.headerEnd }} />
          <span className="theme-mock-lines">
            <b />
            <i />
          </span>
          <span className="theme-mock-go" style={{ background: theme.primary }}>
            Go
          </span>
        </div>
        <span className="theme-mock-button" style={{ background: theme.primary }}>
          Start Challenge
        </span>
      </div>
      <div className="theme-mock-nav">
        {['Home', 'Map', 'Quests', 'Ranks'].map((label, i) => (
          <span key={label} style={i === 0 ? { color: theme.primary } : undefined}>
            {label}
          </span>
        ))}
      </div>
    </div>
  );
}
