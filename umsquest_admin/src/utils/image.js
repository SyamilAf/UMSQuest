// Photos are stored in Firestore as base64 JPEG (no Firebase Storage, which
// needs the paid plan). A Firestore document is capped at 1 MB, so every
// upload is resized and compressed in the browser first.

const FULL_MAX_EDGE = 1280;
const FULL_MAX_BYTES = 450 * 1024; // keeps the full image well under the 1 MB document limit
const THUMB_MAX_EDGE = 360;

function loadImage(file) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(url);
      resolve(img);
    };
    img.onerror = () => {
      URL.revokeObjectURL(url);
      reject(new Error('This file could not be read as an image.'));
    };
    img.src = url;
  });
}

function render(img, maxEdge, quality) {
  const scale = Math.min(1, maxEdge / Math.max(img.naturalWidth, img.naturalHeight));
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(img.naturalWidth * scale);
  canvas.height = Math.round(img.naturalHeight * scale);
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#ffffff'; // transparent PNGs get a white background, not black
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  return canvas.toDataURL('image/jpeg', quality).split(',')[1];
}

const byteSize = (base64) => Math.floor((base64.length * 3) / 4);

/** Returns { full, thumb } base64 JPEG strings (no data: prefix). */
export async function compressCoverImage(file) {
  if (!file.type.startsWith('image/')) throw new Error('Please choose an image file (JPG, PNG or WebP).');
  if (file.size > 20 * 1024 * 1024) throw new Error('This image is larger than 20 MB. Please choose a smaller one.');

  const img = await loadImage(file);
  let quality = 0.8;
  let full = render(img, FULL_MAX_EDGE, quality);
  while (byteSize(full) > FULL_MAX_BYTES && quality > 0.4) {
    quality -= 0.1;
    full = render(img, FULL_MAX_EDGE, quality);
  }
  if (byteSize(full) > FULL_MAX_BYTES) full = render(img, 960, 0.6);

  const thumb = render(img, THUMB_MAX_EDGE, 0.7);
  return { full, thumb, width: img.naturalWidth, height: img.naturalHeight };
}

const TEMPLATE_MAX_EDGE = 2000;
const TEMPLATE_MAX_BYTES = 850 * 1024;

/**
 * Certificate template: kept sharp (up to 2000px) because players download
 * it, while staying under the 1 MB document limit.
 * Returns { image, mime, width, height, thumb }.
 */
export async function compressTemplateImage(file) {
  if (!file.type.startsWith('image/')) throw new Error('Please choose an image file (JPG, PNG or WebP).');
  if (file.size > 25 * 1024 * 1024) throw new Error('This image is larger than 25 MB. Please choose a smaller one.');

  const img = await loadImage(file);
  if (Math.min(img.naturalWidth, img.naturalHeight) < 600) {
    throw new Error('This design is too small to print well. Export it at least 1200px wide.');
  }
  let edge = TEMPLATE_MAX_EDGE;
  let quality = 0.9;
  let image = render(img, edge, quality);
  while (byteSize(image) > TEMPLATE_MAX_BYTES && (quality > 0.6 || edge > 1400)) {
    if (quality > 0.6) quality -= 0.1;
    else edge -= 200;
    image = render(img, edge, quality);
  }
  if (byteSize(image) > TEMPLATE_MAX_BYTES) throw new Error('This design is too detailed to store. Try exporting it as a JPG.');

  const scale = Math.min(1, edge / Math.max(img.naturalWidth, img.naturalHeight));
  return {
    image,
    mime: 'image/jpeg',
    width: Math.round(img.naturalWidth * scale),
    height: Math.round(img.naturalHeight * scale),
    thumb: render(img, THUMB_MAX_EDGE, 0.75),
  };
}

const FRAME_EDGE = 512;
const FRAME_MAX_BYTES = 850 * 1024;

function renderPng(img, edge) {
  const canvas = document.createElement('canvas');
  canvas.width = edge;
  canvas.height = edge;
  const ctx = canvas.getContext('2d');
  // Fit inside a transparent square, centred.
  const scale = Math.min(edge / img.naturalWidth, edge / img.naturalHeight);
  const w = img.naturalWidth * scale;
  const h = img.naturalHeight * scale;
  ctx.drawImage(img, (edge - w) / 2, (edge - h) / 2, w, h);
  return { canvas, ctx, data: canvas.toDataURL('image/png').split(',')[1] };
}

/**
 * Profile frame: a square PNG that keeps its transparency.
 * Returns { image, mime, width, height, thumb, transparentCentre }.
 * transparentCentre is false when the middle is solid, which would cover
 * the player's photo.
 */
export async function compressFrameImage(file) {
  if (file.type !== 'image/png' && file.type !== 'image/webp') {
    throw new Error('Frames need a transparent background. Please upload a PNG (or WebP) file.');
  }
  if (file.size > 20 * 1024 * 1024) throw new Error('This image is larger than 20 MB. Please choose a smaller one.');

  const img = await loadImage(file);
  let edge = FRAME_EDGE;
  let out = renderPng(img, edge);
  while (byteSize(out.data) > FRAME_MAX_BYTES && edge > 256) {
    edge -= 64;
    out = renderPng(img, edge);
  }
  if (byteSize(out.data) > FRAME_MAX_BYTES) throw new Error('This frame is too detailed to store. Try a simpler PNG.');

  // Sample a small square in the middle: it should be see-through.
  const c = Math.round(edge / 2);
  const r = Math.max(2, Math.round(edge * 0.05));
  const pixels = out.ctx.getImageData(c - r, c - r, r * 2, r * 2).data;
  let transparent = 0;
  for (let i = 3; i < pixels.length; i += 4) if (pixels[i] < 40) transparent++;
  const transparentCentre = transparent / (pixels.length / 4) > 0.8;

  return {
    image: out.data,
    mime: 'image/png',
    width: edge,
    height: edge,
    thumb: renderPng(img, 160).data,
    transparentCentre,
  };
}

const BADGE_MAX_BYTES = 600 * 1024;

function toBase64(buffer) {
  const bytes = new Uint8Array(buffer);
  let binary = '';
  for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(binary);
}

function ascii(bytes, start, length) {
  return String.fromCharCode(...bytes.subarray(start, start + length));
}

/** True for animated GIF, WebP and PNG (APNG) files. */
export function isAnimatedImage(bytes, mime) {
  if (mime === 'image/gif') {
    let frames = 0;
    for (let i = 0; i < bytes.length - 2; i++) {
      if (bytes[i] === 0x21 && bytes[i + 1] === 0xf9 && bytes[i + 2] === 0x04 && ++frames > 1) return true;
    }
    return false;
  }
  if (mime === 'image/webp') {
    return ascii(bytes, 12, 4) === 'VP8X' && (bytes[20] & 0x02) === 0x02;
  }
  if (mime === 'image/png') {
    for (let i = 8; i < Math.min(bytes.length, 4096); i++) {
      if (bytes[i] === 0x61 && ascii(bytes, i, 4) === 'acTL') return true;
      if (bytes[i] === 0x49 && ascii(bytes, i, 4) === 'IDAT') return false;
    }
  }
  return false;
}

/**
 * Badge art. Animated GIF/WebP/PNG files are stored exactly as uploaded
 * (re-drawing them would keep only the first frame); still images are
 * resized to a 512px PNG with their transparency.
 * Returns { image, mime, animated, width, height, thumb, square, kb }.
 */
export async function prepareBadgeImage(file) {
  const allowed = ['image/png', 'image/webp', 'image/gif', 'image/jpeg'];
  if (!allowed.includes(file.type)) throw new Error('Please upload a PNG, WebP or GIF file.');

  const buffer = await file.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  const animated = isAnimatedImage(bytes, file.type);
  const img = await loadImage(file);
  if (Math.min(img.naturalWidth, img.naturalHeight) < 96) {
    throw new Error('This image is too small. Use at least 256 × 256 px.');
  }
  const square = Math.abs(img.naturalWidth - img.naturalHeight) <= Math.max(img.naturalWidth, img.naturalHeight) * 0.05;
  const thumb = renderPng(img, 160).data;

  if (animated) {
    if (bytes.length > BADGE_MAX_BYTES) {
      throw new Error(
        `This animation is ${Math.round(bytes.length / 1024)} KB. Keep it under ${BADGE_MAX_BYTES / 1024} KB: export it smaller (256–400 px), shorter, or as WebP.`,
      );
    }
    return {
      image: toBase64(buffer),
      mime: file.type,
      animated: true,
      width: img.naturalWidth,
      height: img.naturalHeight,
      thumb,
      square,
      kb: Math.round(bytes.length / 1024),
    };
  }

  let edge = 512;
  let out = renderPng(img, edge);
  while (byteSize(out.data) > BADGE_MAX_BYTES && edge > 256) {
    edge -= 64;
    out = renderPng(img, edge);
  }
  return {
    image: out.data,
    mime: 'image/png',
    animated: false,
    width: edge,
    height: edge,
    thumb,
    square,
    kb: Math.round(byteSize(out.data) / 1024),
  };
}
