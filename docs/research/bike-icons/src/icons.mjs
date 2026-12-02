// Bike component icons, defined once as tagged geometry on a 24x24 grid
// (live area 2..22, Material keylines). Each icon is a function of the
// environment E = { lv, sw, round } and returns a list of parts:
//
//   k: 'b' body  - closed shape; outlined, or filled in fill styles
//      'l' line  - always stroked
//      'd' dot   - always filled (bolts, pins, bearing balls)
//   ko   - in fill styles, cut out of the shapes below instead of drawn
//   so   - only rendered in fill styles (holes that would be noise as outlines)
//   acc  - the part that identifies the component (palette accent colour)
//   ctx  - context part, only in the "context" level, drawn ghosted
//   det  - extra detail, only in the "detail" level
//   occ  - occludes the parts drawn before it with a small gap
//   w    - stroke width multiplier
//   fa   - replacement part used in fill styles
//   fw   - stroke width multiplier in fill styles
//   tf   - SVG transform
//
// Levels: 'min' (geometric pictogram), 'std' (24 px target), 'det' (48 px+),
// 'ctx' (std + ghosted surroundings that place the part on the bike).

import { V19_brakeCalliper as CAL, V19_shifter as SHI, v19, v19c } from './v19.mjs';

export const G = { ROUND: 1 };
export const f = (n) => +n.toFixed(2);
export const P = (x, y) => `${f(x)} ${f(y)}`;

export function polar(cx, cy, r, deg) {
  const a = (deg * Math.PI) / 180;
  return [cx + r * Math.cos(a), cy + r * Math.sin(a)];
}
export const circ = (cx, cy, r) =>
  `M${P(cx - r, cy)}a${f(r)} ${f(r)} 0 1 0 ${f(2 * r)} 0a${f(r)} ${f(r)} 0 1 0 ${f(-2 * r)} 0Z`;

export function rrect(x, y, w, h, r = 0, keep = false) {
  r = keep ? r : r * G.ROUND;
  r = Math.min(r, w / 2, h / 2);
  if (r <= 0.01) return `M${P(x, y)}h${f(w)}v${f(h)}h${f(-w)}Z`;
  return (
    `M${P(x + r, y)}h${f(w - 2 * r)}a${f(r)} ${f(r)} 0 0 1 ${f(r)} ${f(r)}v${f(h - 2 * r)}` +
    `a${f(r)} ${f(r)} 0 0 1 ${f(-r)} ${f(r)}h${f(-(w - 2 * r))}a${f(r)} ${f(r)} 0 0 1 ${f(-r)} ${f(-r)}` +
    `v${f(-(h - 2 * r))}a${f(r)} ${f(r)} 0 0 1 ${f(r)} ${f(-r)}Z`
  );
}

export function stadium(x1, y1, x2, y2, w) {
  const dx = x2 - x1, dy = y2 - y1, L = Math.hypot(dx, dy);
  const ux = dx / L, uy = dy / L, nx = -uy, ny = ux, h = w / 2;
  if (!G.ROUND) {
    const ax = x1 - ux * h, ay = y1 - uy * h, bx = x2 + ux * h, by = y2 + uy * h;
    return `M${P(ax + nx * h, ay + ny * h)}L${P(bx + nx * h, by + ny * h)}L${P(bx - nx * h, by - ny * h)}L${P(ax - nx * h, ay - ny * h)}Z`;
  }
  return (
    `M${P(x1 + nx * h, y1 + ny * h)}L${P(x2 + nx * h, y2 + ny * h)}` +
    `A${f(h)} ${f(h)} 0 0 0 ${P(x2 - nx * h, y2 - ny * h)}L${P(x1 - nx * h, y1 - ny * h)}` +
    `A${f(h)} ${f(h)} 0 0 0 ${P(x1 + nx * h, y1 + ny * h)}Z`
  );
}

// Capsule whose ends have different radii (crank arm).
export function taper(x1, y1, r1, x2, y2, r2) {
  const dx = x2 - x1, dy = y2 - y1, d = Math.hypot(dx, dy);
  const phi = Math.atan2(dy, dx), psi = Math.acos((r1 - r2) / d);
  const pt = (cx, cy, r, a) => [cx + r * Math.cos(a), cy + r * Math.sin(a)];
  const a1 = pt(x1, y1, r1, phi + psi), a2 = pt(x2, y2, r2, phi + psi);
  const b2 = pt(x2, y2, r2, phi - psi), b1 = pt(x1, y1, r1, phi - psi);
  return `M${P(...a1)}L${P(...a2)}A${f(r2)} ${f(r2)} 0 0 0 ${P(...b2)}L${P(...b1)}A${f(r1)} ${f(r1)} 0 1 0 ${P(...a1)}Z`;
}

// Chain plate: two round ends joined by a waist.
export function plate(x1, y1, x2, y2, re, rw) {
  const dx = x2 - x1, dy = y2 - y1, L = Math.hypot(dx, dy);
  const ux = dx / L, uy = dy / L, nx = -uy, ny = ux;
  const T = (s, t) => P(x1 + ux * s + nx * t, y1 + uy * s + ny * t);
  return (
    `M${T(0, -re)}C${T(L * 0.32, -re)} ${T(L * 0.3, -rw)} ${T(L / 2, -rw)}C${T(L * 0.7, -rw)} ${T(L * 0.68, -re)} ${T(L, -re)}` +
    `A${f(re)} ${f(re)} 0 0 1 ${T(L, re)}C${T(L * 0.68, re)} ${T(L * 0.7, rw)} ${T(L / 2, rw)}` +
    `C${T(L * 0.3, rw)} ${T(L * 0.32, re)} ${T(0, re)}A${f(re)} ${f(re)} 0 0 1 ${T(0, -re)}Z`
  );
}

export function gear(cx, cy, rr, rt, n, { frac = 0.5, tip = 0.55, phase = 0 } = {}) {
  const pitch = 360 / n;
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = phase + i * pitch, hr = (frac * pitch) / 2, ht = hr * tip;
    const p1 = polar(cx, cy, rr, a - hr), p2 = polar(cx, cy, rt, a - ht);
    const p3 = polar(cx, cy, rt, a + ht), p4 = polar(cx, cy, rr, a + hr);
    const nx = polar(cx, cy, rr, a + pitch - hr);
    d += (i === 0 ? `M${P(...p1)}` : '') +
      `L${P(...p2)}A${f(rt)} ${f(rt)} 0 0 1 ${P(...p3)}L${P(...p4)}A${f(rr)} ${f(rr)} 0 0 1 ${P(...nx)}`;
  }
  return d + 'Z';
}

export function rays(cx, cy, r1, r2, n, phase = 0) {
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = phase + (i * 360) / n;
    d += `M${P(...polar(cx, cy, r1, a))}L${P(...polar(cx, cy, r2, a))}`;
  }
  return d;
}
export const dots = (pts, r) => pts.map(([x, y]) => circ(x, y, r)).join('');
export const ringDots = (cx, cy, rr, n, r, phase = 0) =>
  dots(Array.from({ length: n }, (_, i) => polar(cx, cy, rr, phase + (i * 360) / n)), r);
export const ln = (...pts) => pts.map((p, i) => `${i ? 'L' : 'M'}${P(...p)}`).join('');
// Lightning bolt centred on (cx, cy); point-symmetric, so it sits optically centred.
export function bolt(cx, cy, h, w = h * 0.62) {
  const p = [[0.18, -0.5], [-0.5, 0.1], [-0.06, 0.1], [-0.18, 0.5], [0.5, -0.1], [0.06, -0.1]];
  return p.map(([x, y], i) => `${i ? 'L' : 'M'}${P(cx + x * w, cy + y * h)}`).join('') + 'Z';
}

export const B = (d, o = {}) => ({ k: 'b', d, ...o });
export const L = (d, o = {}) => ({ k: 'l', d, ...o });
export const D = (d, o = {}) => ({ k: 'd', d, ...o });

// --------------------------------------------------------------- the icons

export const ICONS = {};

// FRAME — hardtail diamond, bike faces right (head tube on the right).
ICONS.frame = ({ lv }) => {
  // MTB hardtail, bike faces right; sloping top tube, seat tube runs past the cluster
  const R = [2.6, 15.8], Bb = [9.8, 17.2], S = [8, 8.6], T = [7.6, 5.4], H1 = [18.9, 6.4], H2 = [19.8, 9.8];
  if (lv === 'min') return [L(ln(R, Bb, S, R) + ln(S, H1, H2, Bb))];
  return [
    L(ln(R, Bb, T) + ln(S, R) + ln(S, H1) + ln(Bb, H2)),
    L(ln(H1, H2), { w: 1.7, occ: true, acc: true }), // head tube
    L(circ(...Bb, 1.7), { occ: true }),
    L(ln([18.3, 4.1], H1), { ctx: true }),
    L(ln(H2, [22.4, 19.6]), { ctx: true }),
    L(ln([10.4, 13.6], [17.8, 9.6]), { det: true, w: 0.5 }),
    D(circ(...R, 0.7), { det: true }),
  ];
};

// FORK — suspension fork, front view.
ICONS.fork = ({ lv }) => {
  if (lv === 'min')
    return [
      L(ln([12, 1.8], [12, 7])),
      B(rrect(5, 7, 14, 2.8, 1.4)),
      L(ln([7.2, 9.8], [7.2, 13.6]) + ln([16.8, 9.8], [16.8, 13.6])),
      L(ln([7.2, 13.6], [7.2, 21]) + ln([16.8, 13.6], [16.8, 21]), { w: 1.9, acc: true }),
    ];
  return [
    L(ln([7.2, 9], [7.2, 13.5]) + ln([16.8, 9], [16.8, 13.5]), { w: 1.2 }), // stanchions
    L('M9.2 15.6C10 12.9 14 12.9 14.8 15.6', { acc: true }), // arch
    B(rrect(5.3, 12.8, 3.8, 9, 1.8), { occ: true, acc: true }),
    B(rrect(14.9, 12.8, 3.8, 9, 1.8), { occ: true, acc: true }),
    L(ln([12, 1.8], [12, 6.8]), { w: 1.3 }), // steerer
    B(rrect(5, 6.6, 14, 2.8, 1.3), { occ: true }), // crown
    L(ln([7.2, 15.2], [7.2, 19.6]) + ln([16.8, 15.2], [16.8, 19.6]), { det: true, w: 0.5 }),
  ];
};

// SHOCK — air shock with eyelets, drawn vertically then turned 45°.
ICONS.shock = ({ lv }) => {
  const tf = 'rotate(45 12 12)';
  const parts = [
    B(circ(12, 3, 2.3), { tf }),
    D(circ(12, 3, 0.85), { tf, ko: true, so: true }),
    B(rrect(9.6, 13.6, 4.8, 5.2, 0.8), { tf }),
    B(rrect(7.8, 5.2, 8.4, 8.4, 2.2), { tf, occ: true, acc: true }), // air can
    B(circ(12, 21, 2.3), { tf, occ: true }),
    D(circ(12, 21, 0.85), { tf, ko: true, so: true }),
  ];
  if (lv !== 'min') parts.push(L(ln([7.8, 10], [16.2, 10]), { tf, ko: true, w: 0.8 })); // sag ring
  parts.push(L(ln([10.6, 16], [13.4, 16]), { tf, det: true, w: 0.6 }));
  return parts;
};

// WHEEL FRONT — wheel + fork leg (the fork only ever holds the front wheel).
ICONS.wheelFront = ({ lv }) => {
  const cx = 13.6, cy = 13.4, r = 7.6;
  const leg = [[cx, cy], [9.6, 4.8], [8.2, 1.8]]; // hub -> lower top -> stanchion top
  if (lv === 'min')
    return [
      L(circ(cx, cy, r)),
      L(ln(leg[0], leg[2]), { w: 1.25, occ: 'x', acc: true }),
      D(circ(cx, cy, 1.5)),
    ];
  return [
    L(circ(cx, cy, r), { fw: 1.4 }),
    // spokes phased so none runs along the fork leg (~247°)
    L(rays(cx, cy, 2.4, r, lv === 'det' ? 12 : 6, lv === 'det' ? 7 : 37), { w: lv === 'det' ? 0.5 : 1 }),
    L(circ(cx, cy, r - 2), { det: true, w: 0.6 }),
    B(stadium(cx, cy, leg[1][0], leg[1][1], 3.4), { occ: 'x', acc: true }),
    L(ln(leg[1], leg[2]), { occ: 'x', acc: true }),
    D(circ(cx, cy, 1.3), { ko: true }),
    L(ln(leg[2], [6.8, -1]) + ln([2, 3], [8.2, 1.8]), { ctx: true }),
  ];
};

// WHEEL REAR — wheel + cassette cog at the hub.
ICONS.wheelRear = ({ lv }) => {
  const cx = 12, cy = 12, r = 9;
  if (lv === 'min')
    return [
      L(circ(cx, cy, r)),
      B(gear(cx, cy, 2.9, 4.1, 8, { frac: 0.5 }), { acc: true }),
    ];
  const parts = [
    L(circ(cx, cy, r), { fw: 1.4 }),
    L(rays(cx, cy, 4.6, r, lv === 'det' ? 12 : 6, 0), { w: lv === 'det' ? 0.5 : 1 }),
    L(circ(cx, cy, r - 2), { det: true, w: 0.6 }),
    B(gear(cx, cy, 3.1, 4.3, 9, { frac: 0.5 }), { occ: true, acc: true }),
    D(circ(cx, cy, 1.1), { ko: true, so: true }),
    L(ln([cx, cy], [22.5, 13.2]) + ln([cx, cy], [18.5, 1.8]), { ctx: true, occ: 'x' }),
  ];
  return parts;
};

// TIRE — knobby ring, no spokes.
ICONS.tire = ({ lv }) => {
  // tread = wide blocks with narrow notches (protruding teeth would read as a gear)
  const tread = gear(12, 12, 8.3, 9.6, 16, { frac: 0.66, tip: 0.86, phase: 11.25 });
  if (lv === 'min')
    return [
      B(circ(12, 12, 9.2) + circ(12, 12, 5.6)),
      L(rays(12, 12, 6.6, 8.2, 12, 15), { ko: true, w: 0.8, acc: true }),
    ];
  return [
    B(tread + circ(12, 12, 5.6), { acc: true }),
    L(rays(12, 12, 6.6, 7.4, 16, 0), { ko: true, w: 0.7, det: lv !== 'det' }),
    L(circ(12, 12, 3.8), { ctx: true }),
    L(rays(12, 12, 1.4, 3.8, 6, 0), { ctx: true, w: 0.6 }),
  ];
};

// BRAKE DISC — braking track + curved spider arms.
ICONS.brakeDisc = ({ lv }) => {
  const arms = (n, r1, r2) => {
    let d = '';
    for (let i = 0; i < n; i++) {
      const a = -90 + (i * 360) / n;
      d += `M${P(...polar(12, 12, r1, a))}Q${P(...polar(12, 12, (r1 + r2) / 2 + 0.6, a + 8))} ${P(...polar(12, 12, r2, a + 38))}`;
    }
    return d;
  };
  if (lv === 'min')
    return [
      B(circ(12, 12, 9) + circ(12, 12, 5.8), { acc: true }),
      L(rays(12, 12, 2.4, 5.8, 5, -90)),
      L(circ(12, 12, 2.2)),
    ];
  return [
    B(circ(12, 12, 9) + circ(12, 12, 5.8), { acc: true }),
    D(ringDots(12, 12, 7.4, 12, 0.6), { ko: true, so: true }),
    D(ringDots(12, 12, 7.4, 12, 0.45), { det: true }),
    L(arms(5, 2.6, 5.8)),
    B(circ(12, 12, 2.4)),
    D(circ(12, 12, 0.9), { ko: true, so: true }),
  ];
};

// CHAINRING — sharp-toothed ring with bolt holes.
ICONS.chainring = ({ lv }) => {
  if (lv === 'min')
    return [B(gear(12, 12, 8.2, 9.8, 12, { frac: 0.5, tip: 0.35 }) + circ(12, 12, 5.4), { acc: true })];
  return [
    B(gear(12, 12, 8.4, 9.9, 18, { frac: 0.48, tip: 0.3 }) + circ(12, 12, 5), { acc: true }),
    D(ringDots(12, 12, 6.7, 4, 0.75, 45), { ko: true, so: true }),
    D(ringDots(12, 12, 6.7, 4, 0.55, 45), { det: true }),
    B(taper(12, 12, 2.6, 4.6, 19.4, 1.6), { ctx: true }),
  ];
};

// CASSETTE — face-on: large cog, mid cog ring and small cog.
ICONS.casette = ({ lv }) => {
  // profile view: sprockets stepping down in size on the freehub body.
  // Face-on, a cassette is indistinguishable from a chainring at 24 px.
  const n = lv === 'det' ? 7 : lv === 'min' ? 4 : 5;
  const x0 = 4, x1 = 19.6, h0 = 19, h1 = lv === 'min' ? 7.4 : 6.4, wb = lv === 'det' ? 1.5 : 2.2;
  const cogs = Array.from({ length: n }, (_, i) => {
    const t = i / (n - 1), x = x0 + (x1 - x0) * t, h = h0 + (h1 - h0) * t;
    return B(rrect(x - wb / 2, 12 - h / 2, wb, h, wb / 2), { occ: true, acc: i === 0 });
  });
  return [
    L(ln([2.2, 12], [21.8, 12]), { w: 0.75, ctx: lv === 'min' }),
    ...cogs,
  ];
};

// CHAIN — waisted plates over three rollers.
ICONS.chain = ({ lv }) => {
  const p = [[4.8, 19.2], [12, 12], [19.2, 4.8]];
  if (lv === 'min')
    return [
      L(plate(...p[1], ...p[2], 3.1, 2.1)),
      L(plate(...p[0], ...p[1], 3.1, 2.1), { occ: 'x' }),
      D(dots(p, 1.25), { acc: true }),
    ];
  return [
    B(plate(...p[1], ...p[2], 3.3, 2.2)),
    B(plate(...p[0], ...p[1], 3.3, 2.2), { occ: 'x' }),
    D(dots(p, 1.3), { ko: true, acc: true }),
    L(plate(...p[1], ...p[2], 2.2, 1.2), { det: true, w: 0.5 }),
  ];
};

// CRANK — tapered arm, spindle end bigger.
ICONS.crank = ({ lv }) => {
  const c1 = [16.3, 7.7], c2 = [6.6, 17.4];
  const parts = [
    B(circ(...c1, 6.8), { ctx: true }),
    B(taper(...c1, 3.9, ...c2, 2.5), { occ: true, acc: true }),
    L(circ(...c1, 1.5), { ko: true }),
    D(circ(...c2, 0.9), { ko: true }),
  ];
  if (lv === 'min') return parts.filter((p) => !p.ctx).slice(0, 2);
  parts.push(L(ln([13.2, 10.8], [9.3, 14.7]), { det: true, w: 0.6 }));
  return parts;
};

// PEDAL — flat platform, top view, with pins and spindle stub.
ICONS.pedal = ({ lv }) => {
  const pins = [[9.8, 7.1], [17.7, 7.1], [9.8, 16.9], [17.7, 16.9]];
  const body = G.ROUND
    ? 'M9.6 4.2Q13.75 5.6 17.9 4.2Q20.6 3.5 20.6 6.6V17.4Q20.6 20.5 17.9 19.8Q13.75 18.4 9.6 19.8Q6.9 20.5 6.9 17.4V6.6Q6.9 3.5 9.6 4.2Z'
    : 'M6.9 4.2Q13.75 6 20.6 4.2V19.8Q13.75 18 6.9 19.8Z';
  const parts = [
    L(ln([1, 12], [4, 12]), { ctx: true, w: 1.6 }),
    B(rrect(3, 10.2, 4.4, 3.6, 0.8)),
    B(body, { occ: true, acc: true }),
  ];
  if (lv !== 'min') parts.push(L(rrect(6.9, 10.3, 9.8, 3.4, 1.7), { ko: true, w: 0.8 }));
  parts.push(D(dots(pins, 1.1), { ko: true }));
  if (lv === 'det') parts.push(D(dots([[13.75, 7.6], [13.75, 16.4]], 1)));
  return parts;
};

// SADDLE — side view, rear left, nose right, with rails.
ICONS.saddle = ({ lv }) => {
  const shell =
    'M2.6 9C2.4 6.8 4.4 5.8 6.8 6.1C9.4 6.4 10.8 7.8 13.4 8.2C15.8 8.6 18.4 8.8 20.2 9.2' +
    'C22 9.6 21.9 11.6 20.2 11.9L12 13.1C8.8 13.6 6.2 13.7 4.4 12.9C3.2 12.3 2.7 10.8 2.6 9Z';
  const rails = 'M6.4 13.4C6.8 16.2 7.8 16.7 9.8 16.7H14.6C16.4 16.7 17.2 15.4 17.6 12.6';
  if (lv === 'min') return [B(shell, { acc: true })];
  return [
    L(ln([12.2, 16.7], [11.2, 22.8]), { ctx: true, w: 1.6 }),
    L(rails),
    B(shell, { occ: true, acc: true }),
    L('M4.8 9.2C7.6 9 9.8 10.4 13 10.8C15.4 11 17.6 11 19.4 10.8', { det: true, w: 0.5 }),
  ];
};

// SEATPOST — dropper post: head, stanchion, collar, lower.
ICONS.seatpost = ({ lv }) => {
  if (lv === 'min')
    return [B(rrect(6.5, 2.8, 11, 3.2, 1.2)), B(rrect(10, 6, 4, 16, 1), { occ: true, acc: true })];
  if (lv === 'ctx')
    return [
      B('M4 4.6C4 3.6 5 3.2 6.6 3.3C9.8 3.6 15 4.3 19.6 5C20.6 5.2 20.6 6.4 19.6 6.6C14.8 7.2 9.6 7.4 6.6 7.4C5 7.4 4 6.4 4 4.6Z', { ctx: true }),
      B(rrect(9.2, 7.4, 5.6, 2.2, 0.8)),
      B(rrect(10.4, 9.6, 3.2, 4.4, 0), { occ: true }),
      B(rrect(9.4, 13.6, 5.2, 2.2, 0.8), { occ: true, acc: true }),
      B(rrect(9.9, 15.6, 4.2, 6.4, 1), { occ: true }),
    ];
  return [
    B(rrect(6.6, 2.4, 10.8, 3.4, 1.2)),
    B(rrect(10.3, 5.8, 3.4, 6.6, 0), { occ: true }),
    B(rrect(9.2, 12, 5.6, 2.6, 0.8), { occ: true, acc: true }),
    B(rrect(9.8, 14.6, 4.4, 7.4, 1.1), { occ: true }),
    L(ln([12, 16.5], [12, 20]), { det: true, w: 0.5 }),
  ];
};

// STEM — side view: steerer clamp, extension, bar clamp around the bar.
ICONS.stem = ({ lv }) => {
  if (lv === 'min')
    return [B(rrect(3.4, 5.6, 4.6, 12.8, 1.2)), L(ln([8, 11.6], [14.6, 11.2]), { w: 1.6 }), L(circ(18.4, 11.2, 3.6), { acc: true })];
  return [
    L(ln([5.7, 18.4], [5.7, 22.6]) + ln([5.7, 1.4], [5.7, 5.6]), { ctx: true, w: 2.2 }),
    B('M7 9.6L16 8.4V14.4L7 14.8Z'),
    B(rrect(3.4, 5.6, 4.6, 12.8, 1.2), { occ: true }),
    B(circ(18.4, 11.2, 3.7), { occ: true, acc: true }),
    L(circ(18.4, 11.2, 1.5), { ko: true }),
    L(ln([4.6, 8.8], [6.8, 8.8]) + ln([4.6, 15.2], [6.8, 15.2]), { det: true, w: 0.6 }),
  ];
};

// COCKPIT — riser bar with grips and stem, front view.
ICONS.cockpit = ({ lv }) => {
  // riser bar, front view: grips are heavy bar ends, not separate shapes
  const bar = 'M6 8.4H6.8C8.6 8.4 8.9 12.4 10.7 12.4H13.3C15.1 12.4 15.4 8.4 17.2 8.4H18';
  const grips = ln([2.2, 8.4], [6.4, 8.4]) + ln([17.6, 8.4], [21.8, 8.4]);
  if (lv === 'min') return [L(bar), L(grips, { w: 1.7, acc: true }), L(ln([12, 12.4], [12, 18.6]))];
  return [
    L(bar),
    L(grips, { w: 1.8, acc: true }),
    L(ln([12, 14], [12, 20.2]), { w: 1.2 }),
    B(rrect(9.8, 10.4, 4.4, 4.2, 1), { occ: true }),
    L(ln([7.2, 9.6], [5.4, 13.6]) + ln([16.8, 9.6], [18.6, 13.6]), { det: true, w: 0.7 }),
    L(ln([12, 20.2], [12, 22.8]), { ctx: true, w: 1.2 }),
  ];
};

// GRIP — lock-on grip: collar + ribbed body.
ICONS.grip = ({ lv }) => {
  const ribs = (xs) => xs.map((x) => ln([x, 10.6], [x, 13.4])).join('');
  const parts = [
    L(ln([0.8, 12], [3.4, 12]), { ctx: true, w: 1.8 }),
    B(rrect(6, 8.2, 15.6, 7.6, 3.8), { acc: true }),
    B(rrect(3, 7.4, 3.8, 9.2, 1), { occ: true }),
  ];
  if (lv === 'min') return [parts[1], parts[2], L(ribs([11.5, 15.5]), { ko: true })];
  parts.push(L(ribs([10.2, 13, 15.8, 18.6]), { ko: true }));
  parts.push(D(circ(4.9, 12, 0.7), { det: true }));
  return parts;
};

// HEADSET — top cap, upper cup, head tube, lower cup, crown race.
ICONS.headset = ({ lv }) => {
  const up = G.ROUND ? 'M5.6 6.4H18.4L16.6 9.6H7.4Z' : 'M5.6 6.4H18.4L16.6 9.6H7.4Z';
  const lo = 'M7.4 14.4H16.6L18.4 17.6H5.6Z';
  if (lv === 'min')
    return [B(up, { acc: true }), B(rrect(7.4, 9.6, 9.2, 4.8, 0)), B(lo, { acc: true })];
  return [
    L(ln([7.6, 10.4], [1.5, 9.4]) + ln([7.6, 13.6], [2, 19]), { ctx: true }),
    B(rrect(9.4, 2.4, 5.2, 2.6, 0.8)),
    B(rrect(7.6, 9.6, 8.8, 4.8, 0)),
    B(up, { occ: true, acc: true }),
    B(lo, { occ: true, acc: true }),
    B(rrect(9.4, 18.6, 5.2, 2.8, 0.8), { occ: true }),
    L(ln([10.2, 5], [10.2, 6.4]) + ln([13.8, 5], [13.8, 6.4]) + ln([10.2, 17.6], [10.2, 18.6]) + ln([13.8, 17.6], [13.8, 18.6]), { w: 0.6 }),
    D(dots([[8.4, 8], [15.6, 8], [8.4, 16], [15.6, 16]], 0.6), { det: true }),
  ];
};

// BOTTOM BRACKET — threaded cups on a shell, spindle through.
ICONS.bottomBracket = ({ lv }) => {
  if (lv === 'min')
    return [B(rrect(7.6, 8.4, 8.8, 7.2, 0)), B(rrect(3.4, 6.2, 4.2, 11.6, 1), { acc: true }), B(rrect(16.4, 6.2, 4.2, 11.6, 1), { acc: true })];
  return [
    B(rrect(1.8, 10.4, 20.4, 3.2, 1)),
    B(rrect(7.6, 8.2, 8.8, 7.6, 0), { occ: true }),
    B(rrect(4, 6, 4, 12, 1), { occ: true, acc: true }),
    B(rrect(16, 6, 4, 12, 1), { occ: true, acc: true }),
    L(ln([6, 8.4], [6, 15.6]) + ln([18, 8.4], [18, 15.6]), { ko: true, w: 0.6 }),
    L(ln([2.2, 10.2], [2.2, 1.5]) + ln([21.8, 13.8], [21.8, 22.5]), { ctx: true, w: 1.5 }),
  ];
};

// DERAILLEUR — mount bolt, parallelogram, cage with two jockey wheels.
ICONS.derailleur = ({ lv }) => {
  const m = [16.2, 4.4], u = [9.4, 12.2], lo = [12.8, 18.8];
  const para = 'M14.4 3.2L18.6 5.6L12.6 12.8L8.4 10.4Z';
  const parts = [
    B(gear(4.6, 3.6, 4.4, 5.6, 10), { ctx: true }),
    B(para),
    B(circ(...m, 2.4), { occ: true }),
    D(circ(...m, 0.9), { ko: true, so: true }),
    B(stadium(...u, ...lo, 6.4), { occ: true }),
    D(dots([u, lo], 1.5), { ko: true, acc: true }),
  ];
  if (lv === 'min') return parts.filter((p) => !p.ctx && !p.so);
  parts.push(L(gear(...u, 1.9, 2.5, 8) + gear(...lo, 1.9, 2.5, 8), { det: true, w: 0.4 }));
  return parts;
};

// SHIFTER — rider's top view: bar and grip drawn thin, pod behind the bar with
// a long thumb paddle and a short release.
ICONS.shifter = ({ lv }) => {
  const parts = [
    L(ln([1.6, 5.2], [14.6, 5.2]) + rrect(14.6, 3, 7.6, 4.4, 2.2), { w: 0.6 }), // bar + grip
    B(stadium(6.2, 12.4, 6.6, 19.2, 2.6)), // release lever
    B(stadium(10.2, 11.6, 19.2, 17, 3.6), { acc: true }), // thumb paddle
    B(rrect(2.8, 7.6, 10.4, 6.4, 2.2), { occ: true }), // pod
    B(rrect(5.4, 3, 3.6, 5, 0.8), { occ: true }), // clamp
  ];
  if (lv === 'min') return [parts[0], parts[2], parts[3]];
  parts.push(L(ln([10.4, 10.8], [12, 10.8]), { det: true, w: 0.6 }));
  return parts;
};

// BRAKE LEVER — rider's top view: bar and grip drawn thin, the blade runs in
// front of the grip (the shifter sits behind it).
ICONS.brakeLever = ({ lv }) => {
  const parts = [
    L(ln([1.6, 16], [14.6, 16]) + rrect(14.6, 13.8, 7.6, 4.4, 2.2), { w: 0.6 }), // bar + grip
    L('M9.8 9.8C13.6 10.6 17.4 10.8 20.8 10.4C21.8 10.3 22.2 11 21.8 11.8', { w: 1.4, acc: true }), // blade
    B(rrect(4.4, 12.8, 3.6, 6, 0.8), { occ: true }), // clamp
    B(rrect(1.8, 6.6, 9.6, 6.2, 2.2), { occ: true }), // master cylinder
    D(circ(9.8, 9.8, 0.9), { ko: true }), // pivot
  ];
  if (lv === 'min') return parts.slice(0, 4);
  parts.push(L(ln([4, 7.8], [9, 7.8]), { det: true, w: 0.6 }));
  return parts;
};

// BRAKE CALLIPER — the v1.9 caliper outline (no rotor), piston bolt cut out.
ICONS.brakeCalliper = ({ lv }) => {
  const holes = CAL.circles.map((x) => circ(...v19c(x))).join('');
  if (lv === 'min') return [B(v19(CAL.paths[0]), { acc: true }), D(circ(...v19c(CAL.circles[2])), { ko: true })];
  return [B(v19(CAL.paths[0]), { acc: true }), D(holes, { ko: true }), L(v19(CAL.paths[1]), { ctx: true })];
};

// BRAKE PAD — backing plate with tab and hole, friction compound.
ICONS.brakePad = ({ lv }) => {
  const r = 2.6 * G.ROUND, t = 3 * G.ROUND;
  const a = (rx, dx, dy) => (rx ? `a${f(rx)} ${f(rx)} 0 0 1 ${f(dx)} ${f(dy)}` : `l${f(dx)} ${f(dy)}`);
  const plate =
    `M9 9.6V${f(6.6 + (3 - t))}` + (t ? `a3 3 0 0 1 6 0` : `H15`) + `V9.6H${f(20 - r)}` +
    (r ? a(r, r, r) : `H20`) + `V${f(20.6 - r)}` + (r ? a(r, -r, r) : `V20.6`) + `H${f(4 + r)}` +
    (r ? a(r, -r, -r) : `H4`) + `V${f(9.6 + r)}` + (r ? a(r, r, -r) : `V9.6`) + 'Z';
  const parts = [
    B(plate),
    L(circ(12, 6.6, 0.9), { ko: true }),
    L(rrect(6.6, 12.2, 10.8, 5.8, 1.4), { ko: true, acc: true }),
  ];
  if (lv === 'min') return [parts[0], parts[1]];
  parts.push(L(ln([12, 12.2], [12, 18]), { det: true, w: 0.6 }));
  return parts;
};

// BATTERY — e-bike battery: cell with terminal and bolt.
ICONS.battery = ({ lv }) => [
  B(rrect(9.4, 1.8, 5.2, 2.4, 0.6)),
  B(rrect(6, 4.2, 12, 17.8, 2.4), { occ: true }),
  D(bolt(12, 13.1, 10.4, 6.6), { ko: true, acc: true }),
  L(ln([8.6, 19.4], [15.4, 19.4]), { det: true, w: 0.5 }),
];

// MOTOR — finned housing, shaft and bolt.
ICONS.motor = ({ lv }) => {
  const parts = [
    L(ln([17.6, 14.4], [21.8, 14.4]), { w: 1.2 }),
    B(rrect(15.6, 10.4, 2.8, 8, 0.8)),
    B(rrect(2.2, 8.6, 13.8, 11.6, 2.6), { occ: true }),
    D(bolt(19, 5, 7.6, 5), { acc: true }),
  ];
  if (lv !== 'min') parts.push(L(ln([5.6, 11.8], [12.6, 11.8]) + ln([5.6, 14.4], [12.6, 14.4]) + ln([5.6, 17], [12.6, 17]), { ko: true, w: 0.9 }));
  return parts;
};

// BEARING — outer race, balls, inner race.
ICONS.bearing = ({ lv }) => [
  B(circ(12, 12, 9) + circ(12, 12, 8.6), { fa: B(circ(12, 12, 9) + circ(12, 12, 8.1)) }),
  B(circ(12, 12, 4.4) + circ(12, 12, 4), { fa: B(circ(12, 12, 4.9) + circ(12, 12, 2.6)) }),
  D(ringDots(12, 12, 6.7, lv === 'min' ? 6 : 8, 1.35), { acc: true }),
  L(circ(12, 12, 2.2), { det: true, w: 0.5 }),
];

// EQUIPMENT — short-sleeve jersey with zip.
ICONS.jersey = ({ lv }) => [
  B('M8.4 2.8L3.8 5.2L1.9 11L5.6 12.6L6.6 10.4V21.2H17.4V10.4L18.4 12.6L22.1 11L20.2 5.2L15.6 2.8C15.1 4.4 13.8 5.4 12 5.4C10.2 5.4 8.9 4.4 8.4 2.8Z', { acc: true }),
  ...(lv === 'min' ? [] : [L(ln([12, 5.4], [12, 21.2]), { ko: true, w: 0.8 })]),
  L(ln([6.6, 10.4], [7.1, 6.2]) + ln([17.4, 10.4], [16.9, 6.2]), { det: true, w: 0.5 }),
];

// OTHER — box.
ICONS.other = ({ lv }) => [
  B('M12 2.4L20.4 7V17L12 21.6L3.6 17V7Z'),
  L(ln([3.6, 7], [12, 11.6], [20.4, 7]) + ln([12, 11.6], [12, 21.6]), { ko: true }),
  L(ln([7.8, 4.7], [16.2, 9.3]), { det: true, w: 0.6 }),
];

// SHIFT INNER CABLE — barrel nipple, meandering cable, crimp end.
ICONS.shiftInnerCable = ({ lv }) => [
  L('M5.4 6V15.2A3.3 3.3 0 0 0 12 15.2V8.8A3.3 3.3 0 0 1 18.6 8.8V19.2'),
  B(rrect(3.6, 2, 3.6, 4, 0.8), { acc: true }),
  B(rrect(17.4, 18.8, 2.4, 3.2, 0.5), { occ: true }),
];

export const ORDER = [
  // grouped like ComponentTypeCategory
  'frame',
  'fork', 'shock',
  'cockpit', 'stem', 'grip', 'headset',
  'shifter', 'bottomBracket', 'crank', 'derailleur', 'chainring', 'casette', 'chain', 'pedal', 'shiftInnerCable',
  'brakeCalliper', 'brakeLever', 'brakePad', 'brakeDisc',
  'wheelFront', 'wheelRear', 'tire',
  'saddle', 'seatpost',
  'battery', 'motor',
  'bearing', 'jersey', 'other',
];
