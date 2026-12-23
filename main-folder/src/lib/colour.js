import { art } from '../house/parts';

/** Below this strength a colour reads as grey. */
const FAINT = 28, BANDS = 24, W = 24, H = 36;
const linear = (v) => { const c = v / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };

/** CIE LCh: lightness 0 to 100, strength, hue in degrees. */
function lch(r8, g8, b8) {
  const [r, g, b] = [linear(r8), linear(g8), linear(b8)];
  const f = (t) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
  const x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047), y = f(0.2126 * r + 0.7152 * g + 0.0722 * b), z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883);
  const A = 500 * (x - y), B = 200 * (y - z);
  return { light: 116 * y - 16, strength: Math.hypot(A, B), hue: ((Math.atan2(B, A) * 180) / Math.PI + 360) % 360 };
}
const pack = (r, g, b) => (Math.round(r) << 16) | (Math.round(g) << 8) | Math.round(b);
export const rgb = (c) => `rgb(${(c >> 16) & 255} ${(c >> 8) & 255} ${c & 255})`;

/** The strongest hue in some pixels. Mostly grey ones give their average. */
export function dominant(pixels) {
  const count = pixels.length / 4, bands = Array.from({ length: BANDS }, () => [0, 0, 0, 0]), all = [0, 0, 0];
  let colourful = 0;
  for (let i = 0; i < pixels.length; i += 4) {
    const [r, g, b] = [pixels[i], pixels[i + 1], pixels[i + 2]], c = lch(r, g, b);
    all[0] += r; all[1] += g; all[2] += b;
    if (c.strength < FAINT) continue;
    colourful += 1;
    const band = bands[Math.floor((c.hue / 360) * BANDS) % BANDS];
    [1, r, g, b].forEach((v, n) => { band[n] += v * c.strength; });
  }
  if (colourful < count * 0.08) return pack(...all.map((v) => v / count));
  const [weight, r, g, b] = bands.reduce((a, c) => (c[0] > a[0] ? c : a));
  return pack(r / weight, g / weight, b / weight);
}

/** Red round to purple, then white, grey and black. */
export function colourKey(c) {
  const { light, strength, hue } = lch((c >> 16) & 255, (c >> 8) & 255, c & 255);
  if (strength < FAINT) return 1000 - light;
  return Math.round(((hue + 18) % 360) / 24) * 10 + (100 - light) / 20;
}

const STORE = 'marquee-colours';
let known;
const colours = () => {
  if (!known) { try { known = JSON.parse(localStorage.getItem(STORE)) || {}; } catch { known = {}; } }
  return known;
};

function readColour(path) {
  return new Promise((done) => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onerror = () => done(null);
    img.onload = () => {
      const canvas = Object.assign(document.createElement('canvas'), { width: W, height: H });
      const pen = canvas.getContext('2d', { willReadFrequently: true });
      pen.drawImage(img, 0, 0, W, H);
      try { done(dominant(pen.getImageData(0, 0, W, H).data)); } catch { done(null); }
    };
    // Its own address, so a copy the page already has can't come back without permission to read it.
    img.src = `${art(path, 'w92')}?colour`;
  });
}

/** Works out the colours it doesn't know, a few at a time, and remembers them. */
export async function findColours(paths, seen) {
  const all = colours(), wanted = [...new Set(paths)].filter((p) => p && all[p] == null);
  if (!wanted.length) return seen({ ...all });
  let since = 0;
  const work = async () => {
    for (let path = wanted.pop(); path; path = wanted.pop()) {
      const c = await readColour(path);
      if (c != null) all[path] = c;
      since += 1;
      if (since % 60 === 0) seen({ ...all });
    }
  };
  await Promise.all(Array.from({ length: 10 }, work));
  try { localStorage.setItem(STORE, JSON.stringify(all)); } catch { /* It can be worked out again. */ }
  return seen({ ...all });
}
