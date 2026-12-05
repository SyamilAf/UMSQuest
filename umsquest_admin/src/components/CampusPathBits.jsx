import { pathTypeOf } from '../data/campusPathsData';

export function PathActiveChip({ active }) {
  return <span className={`chip ${active ? 'chip-ok' : 'chip-muted'}`}>{active ? 'In use' : 'Off'}</span>;
}

export function PathTypeChip({ type }) {
  const t = pathTypeOf(type);
  return (
    <span className={`chip ${t.chip}`}>
      <i className="path-swatch" style={{ background: t.color }} aria-hidden />
      {t.label}
    </span>
  );
}

/** On/off switch for "used by the app". */
export function ActiveSwitch({ checked, onChange, disabled, label }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      className={`switch ${checked ? 'on' : ''}`}
      onClick={(e) => {
        e.stopPropagation();
        onChange(!checked);
      }}
      disabled={disabled}
    >
      <span className="switch-knob" />
    </button>
  );
}
