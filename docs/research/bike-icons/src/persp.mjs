// "3/4" family: parts seen in perspective — discs become ellipses, tubes
// become cylinders, flat parts get a visible thickness. `t` sets the face tint
// in the shaded rendering (top faces light, sides dark).
import { circ, rrect, stadium, taper, plate, gear, rays, dots, ringDots, ln, bolt, polar, P, f, B, L, D } from './icons.mjs';
import { xf, turn } from './affine.mjs';
import { V19_brakeCalliper as CAL, V19_shifter as SHI, v19, v19c } from './v19.mjs';

export const PERSP = {};
const W = PERSP;

export const ell = (cx, cy, rx, ry) =>
  `M${P(cx - rx, cy)}a${f(rx)} ${f(ry)} 0 1 0 ${f(2 * rx)} 0a${f(rx)} ${f(ry)} 0 1 0 ${f(-2 * rx)} 0Z`;
// cylinder lying along x, front face on the right
const cylH = (cx, cy, r, d, k = 0.42) => {
  const rx = r * k;
  return {
    side: `M${P(cx - d, cy - r)}A${f(rx)} ${f(r)} 0 0 0 ${P(cx - d, cy + r)}H${f(cx)}A${f(rx)} ${f(r)} 0 0 0 ${P(cx, cy - r)}Z`,
    face: ell(cx, cy, rx, r),
    rx,
  };
};
// standing cylinder, top face visible
const cylV = (cx, y1, y2, r, k = 0.36) => {
  const ry = r * k;
  return {
    side: `M${P(cx - r, y1)}A${f(r)} ${f(ry)} 0 0 1 ${P(cx + r, y1)}V${f(y2)}A${f(r)} ${f(ry)} 0 0 1 ${P(cx - r, y2)}Z`,
    top: ell(cx, y1, r, ry),
    ry,
  };
};
const SIDE = 0.45, TOP = 0.1, FACE = 0.2;
// flat part with thickness: a shifted copy behind, the part in front
const ext = (d, dx, dy, o = {}) => [
  B(d, { t: SIDE, ...o, tf: `translate(${dx} ${dy}) ${o.tf ?? ''}`.trim() }),
  B(d, { occ: true, t: FACE, ...o }),
];
const cyl = (c, o = {}, fo = {}) => [B(c.side, { t: SIDE, ...o }), B(c.face ?? c.top, { occ: true, t: c.top ? TOP : FACE, ...fo })];
// box: front face at (x, y, w, h), depth going up-right by (dx, dy)
const box = (x, y, w, h, dx, dy, o = {}) => [
  B(`M${P(x, y)}L${P(x + dx, y - dy)}H${f(x + w + dx)}L${P(x + w, y)}Z`, { t: TOP, ...o, occ: o.occ }),
  B(`M${P(x + w, y)}L${P(x + w + dx, y - dy)}V${f(y + h - dy)}L${P(x + w, y + h)}Z`, { t: SIDE, ...o, occ: true }),
  B(rrect(x, y, w, h, 0.6), { t: FACE, ...o, occ: true }),
];
// left (visible) half of a ring around a cylinder lying along x
const ribs = (xs, cy, r, rx) => xs.map((x) => `M${P(x, cy - r)}A${f(rx)} ${f(r)} 0 0 0 ${P(x, cy + r)}`).join('');

W.frame = () => {
  const R = [3, 15.8], Bb = [10, 17], T = [7.6, 5], S = [8, 8.4], H1 = [18.6, 6.6], H2 = [19.3, 10];
  return [
    B(stadium(...R, ...S, 0.9)),
    B(stadium(...R, ...Bb, 1.1), { occ: true }),
    B(stadium(...Bb, ...T, 1.7), { occ: true }),
    B(stadium(...S, ...H1, 1.7), { occ: true }),
    B(stadium(...H2, ...Bb, 2.2), { occ: true }),
    B(stadium(18.5, 6, 19.4, 10.4, 2.6), { occ: true, t: SIDE }),
    B(ell(...Bb, 1.4, 2.4), { occ: true, t: FACE }),
  ];
};

// near leg low, far leg high, slanted crown
W.fork = () => [
  L(ln([12.4, 1.6], [12.4, 6.2]), { w: 1.2 }),
  L(ln([16.8, 7.6], [16.8, 11.4]), { w: 1 }),
  B(rrect(15.2, 11, 3.2, 8.6, 1.6), { occ: true, t: SIDE }),
  L('M8.8 15.4C10.4 11.8 13.4 10.8 15.2 13.2', { occ: 'x' }),
  L(ln([7, 9.4], [7, 13]), { w: 1 }),
  B(rrect(5.2, 12.6, 3.6, 9.4, 1.8), { occ: true, t: FACE }),
  B('M4.6 8.4Q4.4 7 5.8 6.8L17.6 5Q19 4.8 19.2 6.2L19.3 7.2Q19.4 8.2 18.4 8.4L6 10.4Q4.8 10.6 4.6 9.4Z', { occ: true, t: TOP }),
];

// air shock with piggyback reservoir, cylinders, turned 40°
W.shock = () => {
  const tf = 'rotate(40 12 12)';
  const pig = cylV(16.6, 7.4, 11.8, 1.5, 0.4), shaft = cylV(12, 12.4, 18, 1.7, 0.4), can = cylV(12, 6.2, 12.4, 3.8, 0.34);
  const e1 = cylH(13, 3.4, 2, 2, 0.42), e2 = cylH(13, 20.2, 2, 2, 0.42);
  return [
    ...cyl(pig, { tf }, { tf }),
    L(ln([15.2, 9.6], [15.8, 9.6]), { tf, w: 0.9 }),
    ...cyl(shaft, { tf, occ: true }, { tf }),
    ...cyl(can, { tf, occ: true }, { tf }),
    ...cyl(e1, { tf, occ: true }, { tf }),
    ...cyl(e2, { tf, occ: true }, { tf }),
    D(ell(13, 3.4, 0.35, 0.8) + ell(13, 20.2, 0.35, 0.8), { tf, ko: 'all' }),
  ];
};

// riser bar from the front: grips as cylinders showing their outer ends,
// stem running back to the steerer cap
W.cockpit = () => {
  const g = cylH(22, 11, 1.9, 5.2, 0.45), mirror = 'matrix(-1 0 0 1 24 0)';
  return [
    B('M10.4 12.6L10.6 6.2H13.4L13.6 12.6Z', { t: SIDE }),
    ...cyl(cylV(12, 6.2, 7.4, 1.6, 0.5), { occ: true }, {}),
    L('M6.4 11C8.6 11 9 14 11 14H13C15 14 15.4 11 17.6 11', { w: 1.3, occ: 'x' }),
    B(g.side, { occ: true, t: SIDE, tf: mirror }),
    B(g.face, { occ: true, t: FACE, tf: mirror }),
    ...cyl(g, { occ: true }, {}),
  ];
};

// steerer clamp, body, bar clamp with its bore
W.stem = () => {
  const sc = cylV(7.2, 6.6, 17.4, 3.4, 0.34), bc = cylH(17.6, 11.2, 4.4, 3, 0.44);
  return [
    B(sc.side, { t: SIDE }),
    B(sc.top + ell(7.2, 6.6, 1.7, 0.6), { occ: true, t: TOP }),
    B('M9.4 7.8L15 7.4V15.2L9.4 14.8Z', { occ: true, t: FACE }),
    B(bc.side, { occ: true, t: SIDE }),
    B(bc.face + ell(17.6, 11.2, 0.95, 2.1), { occ: true, t: FACE }),
  ];
};

// lying grip, end plug facing the viewer, ribbed
W.grip = () => {
  const tf = 'rotate(-30 12 12)';
  const bar = cylH(5.6, 12, 1.9, 4.2), col = cylH(7.8, 12, 4.8, 2.2), body = cylH(19.2, 12, 4.2, 11.4);
  return [
    ...cyl(bar, { tf }, { tf }),
    ...cyl(col, { tf, occ: true }, { tf }),
    ...cyl(body, { tf, occ: true }, { tf }),
    D(ell(19.2, 12, 0.8, 1.9), { tf, ko: true }),
    L(ribs([10.4, 12.6, 14.8, 17], 12, 4.2, 1.76), { tf, ko: true, w: 0.7 }),
  ];
};

// head tube section with the cups pressed in, top cap and steerer above
W.headset = () => {
  const st = cylV(12, 2, 9, 1.9, 0.5), cap = cylV(12, 4.2, 5.6, 3.6, 0.36);
  const lo = cylV(12, 16, 17.6, 6.2, 0.34), ht = cylV(12, 9.4, 16, 4.8, 0.34), up = cylV(12, 7.6, 9.4, 6.2, 0.34);
  return [
    ...cyl(lo),
    ...cyl(ht, { occ: true }, { t: SIDE }),
    ...cyl(up, { occ: true }),
    ...cyl(st, { occ: 'x' }),
    ...cyl(cap, { occ: true }),
  ];
};

// the v1.9 trigger shifter with depth
W.shifter = () => {
  const lines = SHI.paths.slice(1).map((d) => v19(d, 0.8)).join('');
  return [
    L(lines, { w: 0.8, tf: 'translate(1.2 -1.1)' }),
    L(lines, { w: 0.8, occ: true }),
    ...ext(v19(SHI.paths[0], 0.8), 1.2, -1.1),
  ];
};

// side view with depth: reservoir, clamp with two bolts, blade
W.brakeLever = () => {
  const blade = 'M10.6 8.8C13.8 9.6 17.2 9.4 19.8 8.2C20.8 7.8 21.4 7 21.8 6';
  return [
    L(blade, { w: 1.2, tf: 'translate(1.2 -1.1)' }),
    L(blade, { w: 1.2, occ: true }),
    ...ext(rrect(5, 8.4, 4.6, 10.4, 1.4), 1.4, -1.2),
    ...ext(rrect(3.2, 5, 8, 4.6, 1.4), 1.4, -1.2),
    D(ell(7.3, 12.6, 0.75, 0.9) + ell(7.3, 15.8, 0.75, 0.9), { ko: true }),
  ];
};

// the v1.9 caliper with depth
W.brakeCalliper = () => [
  ...ext(v19(CAL.paths[0], 0.8), 1.4, -1.4),
  D(CAL.circles.map((x) => circ(...v19c(x, 0.8).slice(0, 2), 0.9)).join(''), { ko: true }),
];

// pad plate with depth and the friction block on top
W.brakePad = () => {
  const plate =
    'M8.4 8.8V6.6a2.6 2.6 0 0 1 5.2 0V8.8H17.6a2.2 2.2 0 0 1 2.2 2.2V17.8a2.2 2.2 0 0 1 -2.2 2.2H4.4a2.2 2.2 0 0 1 -2.2 -2.2V11a2.2 2.2 0 0 1 2.2 -2.2Z';
  return [
    ...ext(plate, 1.8, -1.8),
    D(ell(11, 6.6, 0.8, 0.9), { ko: true }),
    L(rrect(5, 12, 12, 5.4, 1), { ko: true, w: 0.8 }),
  ];
};

// turned rotor
W.brakeDisc = () => {
  const X = (d) => xf(d, turn(12, 12, 0.52, -18));
  return [
    B(X(circ(12, 12, 9.4) + circ(12, 12, 6)), { t: FACE }),
    D(X(ringDots(12, 12, 7.7, 12, 0.6)), { ko: true, so: true }),
    L(X(rays(12, 12, 2.6, 6, 5, -90)), { w: 1 }),
    B(X(circ(12, 12, 2.6)), { occ: true, t: TOP }),
    D(X(circ(12, 12, 0.9)), { ko: true }),
  ];
};

// turned chainring
W.chainring = () => {
  const X = (d) => xf(d, turn(12, 12, 0.5, -18));
  return [
    B(X(gear(12, 12, 8.2, 9.8, 16, { frac: 0.5, tip: 0.4 }) + circ(12, 12, 5.8)), { t: FACE }),
    L(X(rays(12, 12, 2.2, 5.8, 4, 45)), { w: 1.1 }),
    B(X(circ(12, 12, 2.4)), { occ: true, t: TOP }),
    D(X(circ(12, 12, 0.9)), { ko: true }),
  ];
};

// cone of cogs, smallest nearest
W.casette = () =>
  [[6.8, 9.4], [9, 8], [11.1, 6.6], [13.1, 5.3], [14.9, 4]].map(([cx, r], i) =>
    B(xf(gear(cx, 12, r - 1, r, Math.round(r * 2.4), { frac: 0.5, tip: 0.5 }), turn(cx, 12, 0.36)), { occ: i ? true : undefined, t: i === 4 ? FACE : SIDE }),
  ).concat([D(ell(14.9, 12, 0.45, 1.2), { ko: true })]);

// chain with front and back plates and rollers between
W.chain = () => {
  const p = [[5.2, 18.4], [12, 11.6], [18.8, 4.8]];
  const back = { tf: 'translate(1.8 -1.6)', t: SIDE };
  return [
    B(plate(...p[1], ...p[2], 3, 2.1), back),
    B(plate(...p[0], ...p[1], 3, 2.1), { ...back, occ: 'x' }),
    B(plate(...p[1], ...p[2], 3, 2.1), { occ: true, t: FACE }),
    B(plate(...p[0], ...p[1], 3, 2.1), { occ: 'x', t: FACE }),
    D(dots(p, 1.1), { ko: true }),
  ];
};

// platform with depth, pins, spindle
W.pedal = () => {
  const top = 'M5 8.2Q11.2 7.4 17.2 4.4Q19 3.8 19.4 5.8L20.4 12Q20.6 13.8 18.8 14.2Q12.8 15 7.6 17.8Q5.8 18.4 5.4 16.6L4.2 10Q4 8.4 5 8.2Z';
  return [
    L(ln([1.8, 14.6], [5, 12.8]), { w: 1.3 }),
    ...ext(top, 0, 2),
    L('M7.4 12.4L18 9.2', { ko: true, w: 0.8 }),
    D(dots([[6.6, 10], [16.8, 6.4], [18.4, 12.2], [7.8, 15.6]], 0.85), { ko: true }),
  ];
};

// coiled wire, barrel nipple at the end
W.shiftInnerCable = () => [
  L('M17.6 6.6L21.6 2.6', { w: 0.9 }),
  L(ell(8.4, 12.6, 3, 6.4), { w: 0.9 }),
  L(ell(11.6, 12, 3, 6.4), { w: 0.9, occ: 'x' }),
  L(ell(14.8, 11.4, 3, 6.4), { w: 0.9, occ: 'x' }),
  L('M7.2 18.6L4.6 20.6', { w: 0.9 }),
  ...cyl(cylH(4.2, 20.8, 1.5, 2.6, 0.5), { occ: true }, {}),
];

// 3/4 top view with thickness
W.saddle = () => {
  const top = 'M17.8 3.4C20 2.6 21.8 4.2 21 6.4C19.8 9.6 16.8 11.2 16.6 14.6C16.4 17.6 13.8 19.8 9.8 19.8C5.8 19.8 2.6 17.6 2.8 14.6C3 11.6 6.4 10.6 9.6 9.8C13 9 14.8 5 17.8 3.4Z';
  return [
    L('M8 19.6L8.6 22M14.4 18.2L15 21', { w: 0.8 }),
    ...ext(top, 0, 1.8),
    L(ln([8.6, 15.6], [15.2, 8.2]), { ko: true, w: 0.9 }),
  ];
};

// post as a cylinder, clamp barrel across the top
W.seatpost = () => {
  const post = cylV(12, 9.2, 21.4, 2.6, 0.36), clamp = cylH(17.4, 6.6, 2.4, 10.8, 0.42);
  return [
    ...cyl(post),
    ...cyl(clamp, { occ: true }, {}),
    D(ell(17.4, 6.6, 0.45, 1), { ko: true }),
    L(ln([9.4, 15], [14.6, 15]) + ln([9.4, 17.4], [14.6, 17.4]), { ko: true, w: 0.6 }),
  ];
};

// box with the bolt on its front face
W.battery = () => {
  const x = 4.6, y = 7.8, w = 9.6, h = 14, dx = 4.4, dy = 3.4;
  return [
    B(`M${P(x, y)}L${P(x + dx, y - dy)}H${f(x + w + dx)}L${P(x + w, y)}Z`, { t: TOP }),
    B(`M${P(x + w, y)}L${P(x + w + dx, y - dy)}V${f(y + h - dy)}L${P(x + w, y + h)}Z`, { occ: true, t: SIDE }),
    B(rrect(x, y, w, h, 0.6), { occ: true, t: FACE }),
    ...cyl(cylV(11.6, 4.4, 5.6, 1.6, 0.42), { occ: 'x' }, {}),
    D(bolt(x + w / 2, y + h / 2, 8, 5), { ko: true }),
  ];
};

// cylinder with fins, shaft, bolt
W.motor = () => {
  const c = cylH(17.4, 13.4, 7, 10, 0.42);
  return [
    ...cyl(c),
    L(ribs([10.4, 12.8, 15.2], 13.4, 7, 2.94), { ko: true, w: 0.8 }),
    ...cyl(cylH(20.6, 13.4, 1.2, 3.2, 0.42), { occ: true }, {}),
    D(bolt(6.4, 4.4, 6.4, 4), { acc: true }),
  ];
};

W.bearing = () => {
  const c = cylH(15, 12, 8.8, 3.4, 0.42), X = (d) => xf(d, turn(15, 12, 0.42));
  return [
    B(c.side, { t: SIDE }),
    B(c.face + ell(15, 12, 1.5, 3.6), { occ: true, t: FACE }),
    L(X(circ(15, 12, 7.4) + circ(15, 12, 5.2)), { ko: true, w: 0.55 }),
    D(X(ringDots(15, 12, 6.3, 8, 1)), { ko: true }),
  ];
};

// equipment = helmet, three-quarter view with vents and visor
W.jersey = () => [
  B('M2.8 15.4C2.6 9 7.4 4.2 13.2 4.2C18.6 4.2 21.6 8.2 21.4 12.6C21.3 14.6 20.4 15.6 18.6 16.2L14.6 17.6C10.8 18.8 6.4 19 4.4 18C3.4 17.4 2.8 16.6 2.8 15.4Z', { t: FACE }),
  L('M3.4 14.8C7.6 16.4 13.6 15.4 20.8 11.4', { ko: true, w: 0.7 }),
  L('M7 11.6L8.2 8.4M10.6 11.4L11.4 7.2M14.4 10.6L14.8 7M17.8 9.2L17.4 6.6', { ko: true, w: 0.9 }),
  L('M15 17.4C17.8 17.2 20.4 16.4 22 14.6', { w: 1.1 }),
];

// open carton
W.other = () => [
  B('M10.2 7.2L20.4 7.2L19.2 2.8L9.2 2.8Z', { t: SIDE }),
  B('M3.4 10.4L10.2 7.2L7.6 4.4L1.6 7.2Z', { t: SIDE }),
  B('M3.4 10.4L10.2 7.2H20.4L13.6 10.4Z', { occ: true, t: 0.6 }),
  B('M13.6 10.4L20.4 7.2V17.8L13.6 21Z', { occ: true, t: SIDE }),
  B(rrect(3.4, 10.4, 10.2, 10.6, 0.4), { occ: true, t: FACE }),
];

// --- wheels -----------------------------------------------------------------

function tire(cx, cy, r, d, k) {
  const c = cylH(cx, cy, r, d, k);
  return [B(c.side, { t: SIDE }), B(c.face + ell(cx, cy, c.rx * 0.7, r * 0.7), { occ: true, t: FACE })];
}

// wheel between the fork legs: far leg behind, near leg and crown in front
W.wheelFront = () => {
  const cx = 13.2, cy = 14.4, r = 7.6, k = 0.38;
  return [
    L(ln([9.4, 6.2], [9.4, 14.4]), { w: 1.2 }),
    ...tire(cx, cy, r, 1.8, k),
    L(xf(rays(cx, cy, 1.2, r * 0.7, 6, 90), turn(cx, cy, k)), { w: 0.6 }),
    D(ell(cx, cy, 0.6, 1.4)),
    B(stadium(15.8, 6.4, 15.8, 14.4, 2.4), { occ: 'x', t: SIDE }),
    L(ln([12.6, 1.8], [12.6, 4.6]), { w: 1.2 }),
    B(rrect(7.8, 4.2, 9.8, 2.6, 1.2), { occ: true, t: TOP }),
  ];
};

// wheel with the cassette cone on the hub
W.wheelRear = () => {
  const cx = 11.4, cy = 12, r = 9, k = 0.38;
  const cogs = [[12.4, 4.2], [13.5, 3.4], [14.6, 2.6]].map(([x, rr], i) =>
    B(xf(gear(x, cy, rr - 0.8, rr, Math.round(rr * 2.6), { frac: 0.5 }), turn(x, cy, k)), { occ: true, t: i === 2 ? FACE : SIDE }),
  );
  return [
    ...tire(cx, cy, r, 1.8, k),
    L(xf(rays(cx, cy, 1.2, r * 0.7, 6, 90), turn(cx, cy, k)), { w: 0.6 }),
    ...cogs,
    L(ln([14.8, cy], [18.4, cy]), { w: 0.9, occ: 'x' }),
  ];
};

// tire with the tread band facing the viewer
W.tire = () => {
  const cx = 14.6, cy = 12, r = 9.4, d = 3.6, k = 0.4, rx = r * k;
  let tread = '';
  for (let a = 108; a <= 252; a += 18) {
    const c = Math.cos((a * Math.PI) / 180), s = Math.sin((a * Math.PI) / 180);
    tread += ln([cx - d + rx * c + 0.3, cy + r * s], [cx + rx * c - 0.3, cy + r * s]);
  }
  return [...tire(cx, cy, r, d, k), L(tread, { ko: true, w: 0.7 })];
};

// spindle with flanged cups, shell between
W.bottomBracket = () => [
  ...cyl(cylH(5.2, 12, 1.7, 2.8)),
  ...cyl(cylH(7.6, 12, 5.8, 1.4), { occ: true }),
  ...cyl(cylH(15, 12, 4.4, 7.4), { occ: true }),
  ...cyl(cylH(17.4, 12, 5.8, 2.4), { occ: true }),
  ...cyl(cylH(20.4, 12, 1.7, 3), { occ: true }),
];

// arm with thickness, spindle behind
W.crank = () => [
  ...cyl(cylH(15.4, 7.8, 2.2, 4.8, 0.45)),
  ...ext(taper(16.4, 7.6, 3.6, 6.8, 17.2, 2.2), 1.4, -1.2).map((p) => (p.occ ? p : { ...p, occ: true })),
  D(ell(16.4, 7.6, 0.9, 1.4), { ko: true }),
  D(ell(6.8, 17.2, 0.7, 0.9), { ko: true }),
];

// parallelogram and cage with depth, pulleys as short cylinders
W.derailleur = () => {
  const para = 'M14.4 3.2L18.6 5.6L12.6 12.8L8.4 10.4Z', cage = stadium(9.4, 12.2, 12.8, 18.8, 6.2);
  return [
    ...ext(para, 1.4, -1.2),
    ...ext(cage, 1.4, -1.2),
    ...cyl(cylH(10, 12.2, 1.6, 1.4, 0.5), { occ: true }, {}),
    ...cyl(cylH(13.4, 18.8, 1.6, 1.4, 0.5), { occ: true }, {}),
    ...cyl(cylH(17.2, 4.6, 2, 1.6, 0.5), { occ: true }, {}),
  ];
};
