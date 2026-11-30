import { useLayoutEffect, useRef, useState } from 'react';

const fmt = (n) => (n ?? 0).toLocaleString('en-MY');

function useWidth() {
  const ref = useRef(null);
  const [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const ro = new ResizeObserver(([entry]) => setWidth(Math.floor(entry.contentRect.width)));
    ro.observe(el);
    setWidth(Math.floor(el.getBoundingClientRect().width));
    return () => ro.disconnect();
  }, []);
  return [ref, width];
}

/** 0, a round step, ... covering max. */
function niceTicks(max) {
  if (max <= 0) return [0, 1];
  const raw = max / 3;
  const pow = 10 ** Math.floor(Math.log10(raw));
  const step = [1, 2, 5, 10].map((m) => m * pow).find((s) => s >= raw) ?? raw;
  const ticks = [];
  for (let v = 0; v <= max + step * 0.001; v += step) ticks.push(Math.round(v));
  if (ticks[ticks.length - 1] < max) ticks.push(ticks[ticks.length - 1] + step);
  return ticks;
}

const dayLabel = (d, long) =>
  long
    ? d.toLocaleDateString('en-MY', { weekday: 'short', day: 'numeric', month: 'short' })
    : d.toLocaleDateString('en-MY', { day: 'numeric', month: 'short' });

/**
 * One bar per day for daily[valueKey], with a hover tooltip.
 * tooltip(d) -> lines shown under the date.
 */
export function DailyBarChart({ daily, valueKey, title, tooltip, color }) {
  const [ref, width] = useWidth();
  const [hover, setHover] = useState(null);
  const height = 220;
  const pad = { top: 12, right: 8, bottom: 28, left: 36 };
  const max = Math.max(...daily.map((d) => d[valueKey]), 0);
  const ticks = niceTicks(max);
  const top = ticks[ticks.length - 1];
  const innerW = Math.max(0, width - pad.left - pad.right);
  const innerH = height - pad.top - pad.bottom;
  const step = daily.length ? innerW / daily.length : 0;
  const barW = Math.max(2, Math.min(36, step * 0.62));
  const y = (v) => pad.top + innerH - (top ? (v / top) * innerH : 0);
  const labelEvery = daily.length <= 7 ? 1 : daily.length <= 14 ? 2 : daily.length <= 45 ? 5 : 15;
  const now = new Date();
  const todayIndex = daily.findIndex(
    (d) => d.date.getFullYear() === now.getFullYear() && d.date.getMonth() === now.getMonth() && d.date.getDate() === now.getDate(),
  );

  // Rounded top (4px), square at the baseline.
  const bar = (x, h) => {
    const r = Math.min(4, barW / 2, h);
    const yb = pad.top + innerH;
    const yt = yb - h;
    return `M${x},${yb} V${yt + r} Q${x},${yt} ${x + r},${yt} H${x + barW - r} Q${x + barW},${yt} ${x + barW},${yt + r} V${yb} Z`;
  };

  const hovered = hover != null ? daily[hover] : null;

  return (
    <div className="ins-chart" ref={ref}>
      {width > 0 && (
        <svg width={width} height={height} role="img" aria-label={title}>
          {ticks.map((t) => (
            <g key={t}>
              <line x1={pad.left} x2={width - pad.right} y1={y(t)} y2={y(t)} className="ins-grid" />
              <text x={pad.left - 8} y={y(t)} dy="0.32em" textAnchor="end" className="ins-axis">
                {fmt(t)}
              </text>
            </g>
          ))}
          {daily.map((d, i) => {
            const x = pad.left + i * step + (step - barW) / 2;
            const h = top ? (d[valueKey] / top) * innerH : 0;
            const showLabel = (daily.length - 1 - i) % labelEvery === 0;
            return (
              <g key={i}>
                {d[valueKey] > 0 && <path d={bar(x, h)} className={`ins-bar ${hover === i ? 'on' : ''}`} style={color ? { fill: color } : undefined} />}
                {showLabel && (
                  <text x={x + barW / 2} y={height - 8} textAnchor="middle" className={`ins-axis ${i === todayIndex ? 'today' : ''}`}>
                    {i === todayIndex ? 'Today' : daily.length <= 7 ? d.date.toLocaleDateString('en-MY', { weekday: 'short' }) : dayLabel(d.date)}
                  </text>
                )}
                <rect
                  x={pad.left + i * step}
                  y={pad.top}
                  width={step}
                  height={innerH}
                  fill="transparent"
                  onMouseEnter={() => setHover(i)}
                  onMouseLeave={() => setHover(null)}
                  onTouchStart={() => setHover(i)}
                />
              </g>
            );
          })}
          <line x1={pad.left} x2={width - pad.right} y1={pad.top + innerH} y2={pad.top + innerH} className="ins-baseline" />
        </svg>
      )}
      {hovered && (
        <div
          className="ins-tooltip"
          style={{
            left: Math.min(Math.max(pad.left + hover * step + step / 2, 70), width - 70),
            top: Math.max(4, y(hovered[valueKey]) - 64),
          }}
        >
          <strong>{dayLabel(hovered.date, true)}</strong>
          {tooltip(hovered).map((line) => (
            <span key={line}>{line}</span>
          ))}
        </div>
      )}
      <table className="sr-only">
        <caption>{title}</caption>
        <tbody>
          {daily.map((d, i) => (
            <tr key={i}>
              <td>{dayLabel(d.date, true)}</td>
              <td>{tooltip(d).join(', ')}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

