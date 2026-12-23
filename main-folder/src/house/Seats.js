import { useRef, useState } from 'react';
import { clamp, ratingWord } from '../lib/words';
import { arrows, track } from './motion';

/** Your rating, as five seats. */
export function Seats({ rating, size = 14 }) {
  return (
    <span className="row5" style={{ fontSize: size }} role="img" aria-label={rating ? `Rated ${rating} out of 5` : 'Not rated'}>
      {[0, 1, 2, 3, 4].map((i) => <i key={i} className="st" style={{ '--f': clamp((rating || 0) - i, 0, 1) }} />)}
    </span>
  );
}

const ANGLES = [-62, -31, 0, 31, 62];
const place = (a) => ({
  rotate: `${a}deg`,
  left: `${(160 + 129 * Math.sin((a * Math.PI) / 180)) / 3.2}%`,
  top: `${(172 - 129 * Math.cos((a * Math.PI) / 180)) / 1.68}%`,
});

/** Where a finger is round the fan, as a rating. Past the left end clears it. */
export function ratingAt(degrees) {
  return degrees < -85 ? 0 : clamp((Math.floor((degrees + 77.5) / 15.5) + 1) / 2, 0.5, 5);
}

/** Slide round the seats to rate. Half seats count. */
export function Fan({ value = 0, onChange, wide }) {
  const now = useRef(value);
  now.current = value;
  const set = (next) => { if (next !== now.current) { now.current = next; onChange(next); } };
  return (
    <div>
      <div
        className="fan" style={wide && { maxWidth: 560 }} role="slider" tabIndex={0} aria-label="Rating"
        aria-valuemin={0} aria-valuemax={5} aria-valuenow={value} aria-valuetext={value ? `${value}, ${ratingWord(value)}` : 'Not rated'}
        onKeyDown={arrows((way) => set(clamp(now.current + way / 2, 0, 5)))}
        {...track((_, e, box) => {
          const scale = box.width / 320;
          set(ratingAt((Math.atan2(e.clientX - box.left - 160 * scale, 172 * scale - (e.clientY - box.top)) * 180) / Math.PI));
        })}
      >
        {ANGLES.map((a, i) => (
          // A new key when it lights, so the seat drops in again.
          <i key={`${i}${Math.ceil(value) === i + 1}`} className={`st ${Math.ceil(value) === i + 1 ? 'drop' : ''}`} style={{ ...place(a), '--f': clamp(value - i, 0, 1) }} />
        ))}
        <b className="num">{value || ''}</b>
      </div>
      <p className="word" aria-hidden="true">{ratingWord(value)}</p>
    </div>
  );
}

/** Red is always you. Both lit, they close up into one. */
export function SeatPair({ you, them, width = 22 }) {
  return (
    <span className={`pair ${you ? 'you' : ''} ${them ? 'them' : ''}`} style={{ '--w': typeof width === 'number' ? `${width}px` : width }} aria-hidden="true">
      <i /><i />
    </span>
  );
}

const outer = { x: -15.5, y: -92, width: 31, height: 36, rx: 14.3, fill: 'var(--fill)' };
const inner = { x: -12.5, y: -49.5, width: 25, height: 29, rx: 11.5, fill: 'var(--seat)' };
export function Mark() {
  return (
    <svg viewBox="-30 5.5 180 100" aria-hidden="true">
      {ANGLES.map((a) => <rect key={a} {...outer} transform={`translate(60 99) rotate(${a})`} />)}
      {[-54, 0, 54].map((a) => <rect key={a} {...inner} transform={`translate(60 99) rotate(${a})`} />)}
      <rect x="41" y="93" width="38" height="11" rx="5.5" fill="var(--fill)" />
    </svg>
  );
}

/** The time you have, 30 minutes to no limit. */
export function Dial({ value, onChange, min = 30, max = 180, step = 5, label, words }) {
  const now = useRef(value);
  now.current = value;
  const set = (next) => { if (next !== now.current) { now.current = next; onChange(next); } };
  const [held, setHeld] = useState(false);
  const slide = track((_, e, box) => {
    const share = clamp((e.clientX - box.left - 28) / (box.width - 56), 0, 1);
    set(min + Math.round((share * (max - min)) / step) * step);
  }, () => setHeld(false));
  return (
    <div
      className={`dial ${held ? 'held' : ''}`} style={{ '--v': (value - min) / (max - min) }} role="slider" tabIndex={0} aria-label={label}
      aria-valuemin={min} aria-valuemax={max} aria-valuenow={value} aria-valuetext={words}
      onKeyDown={arrows((way) => set(clamp(now.current + way * step, min, max)))}
      {...slide} onPointerDown={(e) => { setHeld(true); slide.onPointerDown(e); }}
    >
      <i />
    </div>
  );
}
