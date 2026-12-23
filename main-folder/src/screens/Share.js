import { useEffect, useMemo, useRef, useState } from 'react';
import { useLibrary, usePair } from '../data/api';
import { favourites } from '../lib/library';
import { level, seatAt, seatPlan } from '../lib/nights';
import { sharedShow } from '../lib/pair';
import { favouritesPicture, filmPicture, seasonPicture, shareSeats, statsPicture } from '../lib/share';
import { clamp } from '../lib/words';
import { block, runner } from '../house/canvas';
import { spring, still } from '../house/motion';
import { art, CloseButton, Segments, Sheet, tell } from '../house/parts';

const W = 360, H = 640;
const LOOKS = {
  night: { ground: '#22080f', soft: '#3b1320', ink: '#ffeee7', muted: '#d3aaa9', fill: '#ffb8a0', seat: '#ff5c43', off: '#54202e', ramp: ['#9c3049', '#c23a45', '#ff5c43', '#ff9a80', '#ffd9cb'] },
  day: { ground: '#ffb8a0', soft: '#f39d84', ink: '#3d0a1b', muted: '#5e2632', fill: '#6b1230', seat: '#d8412f', off: '#f39d84', ramp: ['#ee8a76', '#e2604c', '#d8412f', '#a3263a', '#6b1230'] },
  photo: { ink: '#fff', muted: '#ffe9e2', fill: '#ffb8a0', seat: '#ff5c43', off: 'rgb(255 255 255 / .3)', ramp: ['#9c3049', '#c23a45', '#ff5c43', '#ff9a80', '#ffd9cb'] },
};

const picture = (src) => new Promise((done) => {
  const img = new Image();
  img.crossOrigin = 'anonymous';
  img.onload = () => done(img);
  img.onerror = () => done(null);
  img.src = src;
});
// Its own address: a copy the page already has came without permission to draw from it.
const fromTmdb = (path, size) => (path ? picture(`${art(path, size)}?share`) : Promise.resolve(null));

export default function Share({ of, onClose }) {
  const { items } = useLibrary(), { data: pair } = usePair();
  // Worked out once, when it opens: the page behind may carry on changing.
  const [it] = useState(() => {
    if (of.kind === 'film') return filmPicture(of.detail, of.watched);
    if (of.kind === 'stats') return statsPicture(of);
    if (of.kind === 'favourites') return favouritesPicture(items, favourites(items));
    const { detail, episodes, log } = of.model.state, shared = sharedShow(pair, of.model.id);
    return seasonPicture({ title: detail.name, still: detail.backdrop_path || detail.poster_path, season: of.season, keys: (episodes[of.season] || []).map((e) => `${e.season_number}-${e.episode_number}`), watched: log.watched, partner: shared && pair.name, theirs: shared?.theirs?.seen });
  });
  const [look, setLook] = useState('night'), [both, setBoth] = useState(it.together || false), [photo, setPhoto] = useState(null), [images, setImages] = useState(null);
  const canvas = useRef(), file = useRef(), start = useRef(0), latest = useRef();
  latest.current = { it, look, both, photo, images };
  const run = useMemo(() => runner((now) => {
    if (!canvas.current) return false;
    const t = start.current ? (now - start.current) / 1000 : 0, over = still() || t > 2.2;
    paint(canvas.current, latest.current, over ? 99 : t);
    return Boolean(start.current) && !over;
  }), []);
  useEffect(() => {
    let here = true;
    const wanted = it.posters ? it.posters.map((p) => fromTmdb(p, 'w500')) : it.still ? [fromTmdb(it.still, 'w1280')] : [];
    Promise.all([Promise.all(wanted), document.fonts?.load('800 37px Figtree'), document.fonts?.load('600 17px Figtree')].map((p) => Promise.resolve(p).catch(() => [])))
      .then(([found]) => { if (here) { start.current = performance.now(); setImages((found || []).filter(Boolean)); } });
    return () => { here = false; };
  }, [it]);
  useEffect(() => { run.go(); }, [run, look, both, photo, images]);
  useEffect(() => () => run.stop(), [run]);

  const blob = () => {
    const whole = Object.assign(document.createElement('canvas'), { width: W * 3, height: H * 3 });
    paint(whole, latest.current, 99);
    return new Promise((done, fail) => { whole.toBlob((b) => (b ? done(b) : fail(new Error('No picture'))), 'image/png'); });
  };
  const name = `${it.title.replace(/[\\/:*?"<>|]+/g, ' ').trim()}.png`, phone = window.matchMedia('(pointer: coarse)').matches && Boolean(navigator.canShare);
  const save = (b) => { const url = URL.createObjectURL(b); Object.assign(document.createElement('a'), { href: url, download: name }).click(); setTimeout(() => URL.revokeObjectURL(url), 10000); };
  const send = async () => {
    try {
      const b = await blob(), files = [new File([b], name, { type: 'image/png' })];
      if (phone && navigator.canShare({ files })) await navigator.share({ files });
      else { save(b); tell('Saved to your downloads'); }
    } catch (err) { if (err.name !== 'AbortError') tell("Couldn't make the picture. Try again."); }
  };
  const copy = async () => {
    try { await navigator.clipboard.write([new ClipboardItem({ 'image/png': blob() })]); tell('Copied'); } catch { tell("Your browser wouldn't copy it. Save it instead."); }
  };
  const choose = async (e) => {
    const [picked] = e.target.files;
    e.target.value = '';
    if (!picked) return;
    const url = URL.createObjectURL(picked), img = await picture(url);
    if (img) setPhoto(img); else tell("That photo wouldn't open. Try another.");
  };
  const empty = look === 'photo' && !photo;
  return (
    <Sheet label="Share" onClose={onClose}>
      <div className="between" style={{ marginBottom: 14 }}><h2 className="heading">Share</h2><CloseButton /></div>
      <canvas ref={canvas} width={W * 3} height={H * 3} className="shot" role="img" aria-label={`Preview. ${[it.title, it.big, both ? it.pairLine : it.line].filter(Boolean).join('. ')}`} />
      <div className="stack" style={{ gap: 12, justifyItems: 'center' }}>
        {it.partner && <label className="row" style={{ gap: 10, minHeight: 44 }}><input type="checkbox" className="switch" role="switch" checked={both} onChange={(e) => setBoth(e.target.checked)} /><b className="b">Show {it.partner}</b></label>}
        <Segments label="Look" value={look} options={[['night', 'Night'], ['day', 'Day'], ['photo', 'On a photo']]} onChange={setLook} />
        <input ref={file} type="file" accept="image/*" hidden onChange={choose} />
        {empty ? <button type="button" className="pill" onClick={() => file.current.click()}>Choose a photo</button> : (
          <span className="row" style={{ gap: 8, flexWrap: 'wrap', justifyContent: 'center' }}>
            <button type="button" className="pill" disabled={!images} onClick={send}>{phone ? 'Share' : 'Save the picture'}</button>
            {!phone && window.ClipboardItem && <button type="button" className="pill soft" disabled={!images} onClick={copy}>Copy</button>}
            {look === 'photo' && <button type="button" className="pill soft" onClick={() => file.current.click()}>Another photo</button>}
          </span>
        )}
      </div>
    </Sheet>
  );
}

const cover = (pen, img, x, y, w, h) => {
  const s = Math.max(w / img.width, h / img.height), iw = w / s, ih = h / s;
  pen.drawImage(img, (img.width - iw) / 2, (img.height - ih) / 2, iw, ih, x, y, w, h);
};
const seat = (pen, w, h) => block(pen, -w / 2, -h / 2, w, h, w * 0.448);

/** The whole picture, `t` seconds after the lights start coming up. */
function paint(canvas, { it, look, both, photo, images }, t) {
  const pen = canvas.getContext('2d'), c = LOOKS[look], found = images || [];
  pen.setTransform(canvas.width / W, 0, 0, canvas.height / H, 0, 0);
  pen.fillStyle = c.ground || '#4a3a3f';
  pen.fillRect(0, 0, W, H);
  if (look === 'photo' && photo) {
    cover(pen, photo, 0, 0, W, H);
    // Words have to read over any photo, even a white one.
    const shade = pen.createLinearGradient(0, 0, 0, H);
    [[0, 0.5], [0.35, 0.28], [0.8, 0.72], [1, 0.8]].forEach(([at, a]) => shade.addColorStop(at, `rgb(0 0 0 / ${a})`));
    pen.fillStyle = shade;
    pen.fillRect(0, 0, W, H);
  }
  if (it.seats) seats(pen, c, it.seats, look, both, found[0], t);
  else if (it.house) nights(pen, c, it, t);
  else fan(pen, c, found, t);

  pen.textAlign = 'left';
  pen.textBaseline = 'alphabetic';
  if (it.big) {
    words(pen, it.title, 37, c.ink, 76);
    words(pen, it.big, 58, c.fill, 527);
  } else words(pen, it.title, it.title.length > 34 ? 22 : it.title.length > 17 ? 27 : 37, c.ink, 535, 2);
  words(pen, (both && it.pairLine) || it.line, 17, c.muted, 561, 1, 600);
  // The logo.
  pen.save();
  pen.translate(30, 584);
  pen.scale(28 / 100, 28 / 100);
  pen.translate(30, -5.5);
  const arc = (angles, w, h, y, r) => angles.forEach((a) => { pen.save(); pen.translate(60, 99); pen.rotate((a * Math.PI) / 180); block(pen, -w / 2, y, w, h, r); pen.restore(); });
  pen.fillStyle = c.fill;
  arc([-62, -31, 0, 31, 62], 31, 36, -92, 14.3);
  block(pen, 41, 93, 38, 11, 5.5);
  pen.fillStyle = c.seat;
  arc([-54, 0, 54], 25, 29, -49.5, 11.5);
  pen.restore();
  words(pen, 'Marquee', 19, c.ink, 605, 1, 800, 92);
}

/** Set smaller when it's too long, over two lines if it may be. The last line sits on `base`. */
function words(pen, text, size, colour, base, lines = 1, weight = 800, x = 30) {
  const wide = 300 - (x - 30);
  pen.fillStyle = colour;
  for (let s = size; ; s -= 1) {
    pen.font = `${weight} ${s}px Figtree, sans-serif`;
    if ('letterSpacing' in pen) pen.letterSpacing = `${weight === 800 ? -s * 0.038 : 0}px`;
    const rows = [''];
    text.split(' ').forEach((w) => { const longer = `${rows[rows.length - 1]} ${w}`.trim(); if (rows[rows.length - 1] && pen.measureText(longer).width > wide) rows.push(w); else rows[rows.length - 1] = longer; });
    if ((rows.length <= lines && rows.every((r) => pen.measureText(r).width <= wide)) || s <= 10) {
      rows.slice(0, lines).forEach((r, i, all) => pen.fillText(r, x, base - (all.length - 1 - i) * s * 1.06, wide));
      return;
    }
  }
}

function seats(pen, c, list, look, both, image, t) {
  const places = shareSeats(list.length), top = Math.min(486, ...places.map((p) => p.y - p.h / 2));
  if (look !== 'photo') {
    pen.save();
    pen.beginPath();
    pen.moveTo(0, 0); pen.lineTo(W, 0); pen.lineTo(W, 288); pen.quadraticCurveTo(W / 2, 332, 0, 288);
    pen.closePath();
    pen.clip();
    pen.fillStyle = c.soft;
    pen.fillRect(0, 0, W, 311);
    if (image) cover(pen, image, 0, 0, W, 311);
    pen.restore();
    // Empty rows in front, where there's space.
    const space = top - 322, rows = space > 84 ? [[8, 35, 6, 1], [11, 24, 50, 0.5]] : space > 34 ? [[11, 24, 6, 0.5]] : [];
    rows.forEach(([count, w, bottom, light]) => {
      for (let i = 0; i < count; i += 1) {
        const away = i - (count - 1) / 2, u = away / ((count - 1) / 2);
        pen.save();
        pen.globalAlpha = light;
        pen.fillStyle = c.off;
        pen.translate(180 + away * w * 1.2, top - bottom - w / 2 + 6 - 15 * u * u);
        pen.rotate((-u * 7 * Math.PI) / 180);
        seat(pen, w, w * (66 / 58));
        pen.restore();
      }
    });
  }
  places.forEach((p, i) => {
    const { you, them } = list[i], lit = spring(t - 0.12 - Math.min(0.07 * i, 0.9), 0.5, 0.62);
    pen.save();
    pen.translate(p.x, p.y);
    pen.rotate((p.turn * Math.PI) / 180);
    pen.fillStyle = c.off;
    seat(pen, p.w, p.h);
    if (lit > 0 && (you || (both && them))) {
      pen.globalAlpha = clamp(lit, 0, 1);
      pen.translate(0, p.h / 2);
      pen.scale(0.6 + 0.4 * lit, 0.6 + 0.4 * lit);
      pen.translate(0, -p.h / 2);
      const part = (from, to, colour) => { pen.save(); pen.beginPath(); pen.rect(-p.w / 2 + p.w * from, -p.h / 2, p.w * (to - from), p.h); pen.clip(); pen.fillStyle = colour; seat(pen, p.w, p.h); pen.restore(); };
      if (both) { if (you) part(0, 0.485, c.seat); if (them) part(0.515, 1, c.fill); } else part(0, you, c.seat);
    }
    pen.restore();
  });
}

function nights(pen, c, { house, range }, t) {
  const plan = seatPlan(house, range, 'calendar', 340, 356);
  pen.save();
  pen.translate(10, 98);
  plan.frames.forEach((f, i) => {
    const s = seatAt(house, i);
    if (f.a < 0.02 || !s) return;
    const lit = level(s.minutes, i < house.nights.length ? house.top : house.topMonth);
    pen.globalAlpha = (s.future ? 0.45 : 1) * clamp(t * 4 - f.x / 170, 0, 1);
    pen.fillStyle = lit === null ? c.off : c.ramp[lit];
    block(pen, f.x - f.w / 2, f.y - f.h / 2, f.w, f.h, f.w * 0.42);
  });
  pen.globalAlpha = 1;
  pen.fillStyle = c.muted;
  pen.font = '600 12px Figtree, sans-serif';
  if ('letterSpacing' in pen) pen.letterSpacing = '0px';
  pen.textAlign = 'center';
  pen.textBaseline = 'middle';
  plan.labels.forEach((l) => pen.fillText(l.text, l.x, l.y));
  pen.restore();
}

function fan(pen, c, images, t) {
  const five = images.slice(0, 5), middle = five.length % 2 ? 0 : 0.5;
  five.map((img, i) => [img, i]).reverse().forEach(([img, i]) => {
    // The first is in the middle, then left and right in turn.
    const away = Math.floor((i + 1) / 2) * (i % 2 ? -1 : 1) + middle, up = clamp(spring(t - 0.08 * (4 - i)), 0, 1);
    pen.save();
    pen.globalAlpha = up;
    pen.translate(180, 272 + 231 * 2.2);
    pen.rotate((away * 6.4 * Math.PI) / 180);
    pen.translate(0, -231 * 2.2);
    pen.scale(0.94 + 0.06 * up, 0.94 + 0.06 * up);
    pen.fillStyle = c.ground || '#fff';
    block(pen, -81, -119.5, 162, 239, 18);
    pen.beginPath();
    if (pen.roundRect) pen.roundRect(-77, -115.5, 154, 231, 14); else pen.rect(-77, -115.5, 154, 231);
    pen.clip();
    cover(pen, img, -77, -115.5, 154, 231);
    pen.restore();
  });
}
