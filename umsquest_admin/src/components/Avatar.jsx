// Same rule as the mobile app's UserAvatar: the profile photo when there is
// one, otherwise a coloured circle with the first letter of the name.
const COLORS = ['#16b97a', '#3b82f6', '#f59e0b', '#ef4444', '#8b5cf6', '#ec4899', '#14b8a6', '#f97316'];

function colorFor(name) {
  let hash = 0;
  for (const ch of name) hash = (hash * 31 + ch.charCodeAt(0)) | 0;
  return COLORS[Math.abs(hash) % COLORS.length];
}

export function photoSrc(base64) {
  if (!base64) return null;
  if (base64.startsWith('data:')) return base64;
  const mime = base64.startsWith('iVBOR') ? 'image/png' : 'image/jpeg';
  return `data:${mime};base64,${base64}`;
}

export default function Avatar({ name = '?', photoBase64, size = 40 }) {
  const src = photoSrc(photoBase64);
  return (
    <span
      className="avatar"
      style={{
        width: size,
        height: size,
        fontSize: Math.round(size * 0.42),
        background: src ? '#e5e7eb' : colorFor(name),
      }}
    >
      {src ? <img src={src} alt="" /> : name.trim().charAt(0).toUpperCase() || '?'}
    </span>
  );
}
