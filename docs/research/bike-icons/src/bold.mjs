// "Bold" family: signage-style pictograms. Solid-first silhouettes, few cut-outs,
// and where it helps a different idea than the other families (coil shock,
// petal rotor, bike with the wheel picked out, helmet for equipment).
import { V19_brakeCalliper as CAL, V19_shifter as SHI, v19, v19c } from './v19.mjs';
import { G, circ, rrect, stadium, taper, plate, gear, rays, dots, ringDots, ln, bolt, polar, P, f, B, L, D } from './icons.mjs';

export const BOLD = {};
const K = BOLD;

export function wave(cx, cy, r, a, n, steps = 192) {
  let d = '';
  for (let i = 0; i <= steps; i++) {
    const t = (i / steps) * 2 * Math.PI, rr = r + a * Math.cos(n * t);
    d += `${i ? 'L' : 'M'}${P(cx + rr * Math.cos(t), cy + rr * Math.sin(t))}`;
  }
  return d + 'Z';
}
// rectangle centred on (cx, cy), turned by deg
const quad = (cx, cy, deg, w, h) => {
  const a = (deg * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
  const pts = [[-w / 2, -h / 2], [w / 2, -h / 2], [w / 2, h / 2], [-w / 2, h / 2]].map(([x, y]) => [cx + x * c - y * s, cy + x * s + y * c]);
  return ln(...pts) + 'Z';
};

// heavy-tubed hardtail
K.frame = () => {
  const R = [3, 15.8], Bb = [10.4, 16.6], S = [8.2, 7.8], T = [7.8, 5.2], H1 = [18.4, 7.8], H2 = [19.1, 11];
  return [
    L(ln(R, Bb, T) + ln(S, R) + ln(S, H1, H2, Bb), { w: 1.5 }),
    B(circ(...Bb, 2.3), { occ: true }),
    D(circ(...Bb, 0.9), { ko: true }),
  ];
};

// rigid fork as one U, steerer on top
K.fork = () => [
  L(ln([12, 1.6], [12, 6.6]), { w: 1.4 }),
  L('M6.4 20.8V11.4Q6.4 6.4 11.4 6.4H12.6Q17.6 6.4 17.6 11.4V20.8', { w: 1.6, occ: true }),
  L(ln([5.2, 21.4], [7.6, 21.4]) + ln([16.4, 21.4], [18.8, 21.4]), { w: 1 }),
];

// coil-over shock: spring between two plates
K.shock = () => {
  const tf = 'rotate(45 12 12)';
  let coil = 'M8.4 8.8';
  for (let i = 0; i < 5; i++) coil += `L${i % 2 ? 8.4 : 15.6} ${f(10.4 + i * 1.5)}`;
  return [
    L(ln([12, 4], [12, 20]), { tf, w: 1.2 }),
    L(coil, { tf, w: 0.95, occ: 'x' }),
    B(rrect(7.2, 6.6, 9.6, 2.2, 1), { tf, occ: true }),
    B(rrect(7.2, 16.4, 9.6, 2.2, 1), { tf, occ: true }),
    B(circ(12, 3.4, 2.3) + circ(12, 20.6, 2.3), { tf, occ: true }),
    D(circ(12, 3.4, 0.9) + circ(12, 20.6, 0.9), { tf, ko: 'all' }),
  ];
};

// heavy riser bar, front view, stem and steerer
K.cockpit = () => [
  L(ln([12, 14.6], [12, 21.4]), { w: 1.5 }),
  L('M4.4 8.6H5.6C8.4 8.6 8.6 12.8 11 12.8H13C15.4 12.8 15.6 8.6 18.4 8.6H19.6', { w: 1.2 }),
  L(ln([2.2, 8.6], [6.8, 8.6]) + ln([17.2, 8.6], [21.8, 8.6]), { w: 2.1 }),
  B(rrect(9.4, 10.8, 5.2, 4.8, 1.2), { occ: true }),
];

// side silhouette in one piece: steerer clamp, body, bar clamp round the bar
K.stem = () => [
  B('M7.6 9.6L16.4 7.4V15.6L7.6 14.8Z'),
  B(rrect(3, 4.4, 5.6, 15.2, 1.8), { occ: true }),
  B(circ(17.4, 11.5, 4.6), { occ: true }),
  D(circ(17.4, 11.5, 2.1), { ko: true }),
  L(ln([4.2, 8.2], [7.4, 8.2]) + ln([4.2, 15.6], [7.4, 15.6]), { ko: true, w: 0.7 }),
];

// one fat grip on the diagonal, waffle pattern
K.grip = () => {
  const tf = 'rotate(-45 12 12)';
  const pins = [6.4, 9, 11.6, 14.2].flatMap((x, i) => [[x, i % 2 ? 10 : 11], [x, i % 2 ? 13 : 14]]);
  return [
    L(ln([18.6, 12], [22.6, 12]), { tf, w: 1.3 }),
    B(rrect(2.6, 7.8, 14.6, 8.4, 4.2), { tf }),
    B(rrect(16.4, 7, 3, 10, 1), { tf, occ: true }),
    D(dots(pins, 0.75), { tf, ko: true }),
  ];
};

// exploded on the steerer: cap, upper cup, lower cup, crown race
K.headset = () => [
  L(ln([12, 1.4], [12, 22.6]), { w: 1.1 }),
  B(rrect(7.6, 2.2, 8.8, 2.6, 1.3), { occ: 'x' }),
  B('M4.4 6.6H19.6L17 10.2H7Z', { occ: 'x' }),
  B('M7 13.8H17L19.6 17.4H4.4Z', { occ: 'x' }),
  B(rrect(6.4, 19.2, 11.2, 2.4, 1.2), { occ: 'x' }),
];

// trigger shifter in one piece: clamp tab, diagonal pod, two levers
K.shifter = () => [
  L(ln([14.2, 10.4], [21.2, 6.4]), { w: 1.7 }),
  L(ln([5.6, 17.4], [3.4, 21]), { w: 1.6 }),
  B(rrect(10, 2.4, 4, 6.8, 1)),
  B(stadium(5.4, 16, 15, 10.6, 6.6), { occ: true }),
  D(circ(9.6, 13.4, 1.4), { ko: true }),
];

// cut-away: shell, cups with bearing balls, spindle through
K.bottomBracket = () => [
  L(ln([2.2, 12], [21.8, 12]), { w: 1.5 }),
  B(rrect(8.4, 8, 7.2, 8, 1), { occ: true }),
  B(rrect(3.6, 5.2, 5.4, 13.6, 2.7), { occ: true }),
  B(rrect(15, 5.2, 5.4, 13.6, 2.7), { occ: true }),
  D(dots([[6.3, 8.4], [6.3, 15.6], [17.7, 8.4], [17.7, 15.6]], 1), { ko: true }),
];

// single heavy arm, splined spindle end
K.crank = () => [
  B(taper(16, 8, 4.8, 6.4, 17.6, 2.6)),
  D(gear(16, 8, 1.5, 2.4, 8, { frac: 0.5, tip: 0.7 }), { ko: true }),
  D(circ(6.4, 17.6, 1), { ko: true }),
];

// arm and cage as one silhouette, toothed pulleys
K.derailleur = () => [
  B(stadium(16.6, 4.4, 12.2, 10.4, 4.6)),
  B(stadium(12.2, 10.4, 9.8, 19.4, 7), { occ: true }),
  D(gear(12.2, 10.4, 1.5, 2.3, 8) + gear(9.8, 19.4, 1.5, 2.3, 8), { ko: true }),
  D(circ(16.6, 4.4, 1), { ko: 'all' }),
];

// chunky teeth and a four-arm spider
K.chainring = () => [
  B(gear(12, 12, 7.8, 9.8, 14, { frac: 0.5, tip: 0.45 }) + circ(12, 12, 5.8)),
  L(rays(12, 12, 2, 5.8, 4, 45), { w: 1.3 }),
  B(circ(12, 12, 2.6), { occ: true }),
  D(circ(12, 12, 1), { ko: true }),
];

// face-on, solid with the cog steps cut in
K.casette = () => [
  B(gear(12, 12, 8.4, 9.9, 16, { frac: 0.5, tip: 0.5 })),
  L(circ(12, 12, 6.3) + circ(12, 12, 3.7), { ko: true, w: 0.8 }),
  D(circ(12, 12, 1.3), { ko: true }),
];

// straight run of chain
K.chain = () => {
  const p = [[5.2, 12], [12, 12], [18.8, 12]];
  return [
    B(plate(...p[0], ...p[1], 3.2, 2.1)),
    B(plate(...p[1], ...p[2], 3.2, 2.1), { occ: true }),
    D(dots(p, 1.3), { ko: true }),
  ];
};

// flat pedal: square platform, two windows, pins
K.pedal = () => [
  L(ln([1.6, 12], [5, 12]), { w: 1.6 }),
  B(rrect(4.6, 4, 16, 16, 3.2), { occ: true }),
  B(rrect(8, 6.8, 9.2, 3.4, 1.2), { ko: true }),
  B(rrect(8, 13.8, 9.2, 3.4, 1.2), { ko: true }),
];

// inner wire running through a curved housing
K.shiftInnerCable = () => [
  L('M2.8 21.2L6.4 17.6' + 'M17.6 6.4L21.2 2.8', { w: 0.7 }),
  L('M6.4 17.6C3.6 12 12 3.6 17.6 6.4', { w: 1.9 }),
  D(rrect(1.2, 19.6, 3.2, 3.2, 0.6)),
];

// the v1.9 caliper as one silhouette, bolts cut out
K.brakeCalliper = () => [
  B(v19(CAL.paths[0], 0.88)),
  D(CAL.circles.map((x) => circ(...v19c(x, 0.88).slice(0, 2), 1.1)).join(''), { ko: true }),
];

// on-bike side view: reservoir and clamp block, blade hanging forward
K.brakeLever = () => [
  L('M12.6 8.2C16.2 10.2 18.8 13.8 19.8 18.6C20 19.6 19.4 20.6 18.2 20.4', { w: 2 }),
  B(rrect(2.4, 3.2, 12.4, 5.6, 2.8), { occ: true }),
  B(rrect(3.4, 6.2, 7.6, 9.8, 2.4), { occ: true }),
  D(circ(7.2, 11.4, 1.9), { ko: true }),
];

// a pair of pads, one in front of the other
K.brakePad = () => {
  const pad = (x, y) =>
    `M${P(x + 2.6, y + 2.8)}V${f(y + 1.6)}a1.8 1.8 0 0 1 3.6 0V${f(y + 2.8)}H${f(x + 10.4)}a1.6 1.6 0 0 1 1.6 1.6V${f(y + 11)}` +
    `a1.6 1.6 0 0 1 -1.6 1.6H${f(x + 1.6)}a1.6 1.6 0 0 1 -1.6 -1.6V${f(y + 4.4)}a1.6 1.6 0 0 1 1.6 -1.6Z`;
  return [
    B(pad(2.6, 1.6)),
    D(circ(7, 3.2, 0.7), { ko: true }),
    B(pad(9.4, 8.8), { occ: 'x' }),
    D(circ(13.8, 10.4, 0.7), { ko: true }),
    L(rrect(11.2, 13.4, 8.4, 4.8, 1), { ko: true, w: 0.7 }),
  ];
};

// petal rotor
K.brakeDisc = () => [
  B(wave(12, 12, 9.1, 0.75, 12) + circ(12, 12, 5.8)),
  D(ringDots(12, 12, 7.4, 12, 0.65, 15), { ko: true, so: true }),
  L(rays(12, 12, 2.8, 5.8, 5, -90), { w: 1.3 }),
  B(circ(12, 12, 2.9), { occ: true }),
  D(circ(12, 12, 1.1), { ko: true }),
];

// small bike, the wheel in question drawn heavy
function bike(front) {
  const Ra = [6.9, 16], Fa = [17.1, 16], Bb = [12, 16], S = [9.9, 10.4], H = [15.3, 10.2];
  const thin = { w: 0.5 };
  return [
    L(ln(Ra, Bb, S, Ra) + ln(S, H, Bb) + ln(H, Fa) + ln(S, [9.4, 8.4]) + ln([7.8, 8.4], [11, 8.4]) + ln(H, [14.9, 8.2]) + ln([13.8, 8.2], [16.2, 8.2]), thin),
    L(circ(...(front ? Ra : Fa), 4.2), thin),
    L(circ(...(front ? Fa : Ra), 4.1), { w: 1.6, acc: true, occ: 'x' }),
    D(circ(...(front ? Fa : Ra), 1.4)),
  ];
}
K.wheelFront = () => bike(true);
K.wheelRear = () => bike(false);

// heavy ring with knobs cut in
K.tire = () => {
  const knobs = Array.from({ length: 14 }, (_, i) => {
    const a = (i * 360) / 14, r = i % 2 ? 6.8 : 8.3;
    return quad(...polar(12, 12, r, a), a, 1.3, 1.7);
  }).join('');
  return [B(circ(12, 12, 9.8) + circ(12, 12, 5.3)), D(knobs, { ko: true })];
};

// top view: long nose, flared wings, centre line
K.saddle = () => [
  B('M12 2.4C13.4 2.4 13.9 3.4 14.1 5.2C14.5 9.2 15.8 11.4 18 13C19.6 14.2 20.4 15.6 20.4 17.6C20.4 20.2 18.4 21.6 15.4 21.6H8.6C5.6 21.6 3.6 20.2 3.6 17.6C3.6 15.6 4.4 14.2 6 13C8.2 11.4 9.5 9.2 9.9 5.2C10.1 3.4 10.6 2.4 12 2.4Z'),
  L(ln([12, 6.4], [12, 16.8]), { ko: true, w: 0.8 }),
];

// rigid post, clamp head, saddle rails through it, depth marks
K.seatpost = () => [
  L(ln([2.6, 4.4], [21.4, 4.4]), { w: 0.8 }),
  B(rrect(9.6, 6.8, 4.8, 15.2, 1.4)),
  B(rrect(6, 2.6, 12, 4.4, 1.6), { occ: true }),
  L(ln([10.8, 15.2], [13.2, 15.2]) + ln([10.8, 17.6], [13.2, 17.6]) + ln([10.8, 20], [13.2, 20]), { ko: true, w: 0.7 }),
];

// down-tube battery pack, slanted, bolt upright
K.battery = () => {
  const tf = 'rotate(-35 12 12)';
  return [
    B(rrect(2.4, 7.8, 15.6, 8.4, 3), { tf }),
    B(rrect(17.8, 9.2, 3.4, 5.6, 1), { tf, occ: true }),
    D(bolt(10.7, 13, 6.2, 3.9), { ko: true }),
  ];
};

// motor with a flange, bolt in the housing
K.motor = () => [
  B(rrect(1.8, 10.2, 20.4, 5.2, 1.6)),
  B(circ(12, 12.8, 7.8), { occ: true }),
  D(bolt(12, 12.8, 9, 5.8), { ko: true }),
  D(dots([[3.6, 12.8], [20.4, 12.8]], 0.75), { ko: true }),
];

K.bearing = () => [
  B(circ(12, 12, 9.5) + circ(12, 12, 2.6)),
  L(circ(12, 12, 8.1) + circ(12, 12, 4.7), { ko: true, w: 0.55 }),
  D(ringDots(12, 12, 6.4, 8, 1.3), { ko: true }),
];

// equipment = helmet, side view, visor to the front
K.jersey = () => [
  B('M2.6 15.4C2.6 9.2 7 4.6 12.8 4.6C17.2 4.6 20.4 7.4 21.1 11L22 11.2V13L19.4 14C16.8 15 14.4 15.2 11.6 15.6L5 16.8C3.6 17 2.6 16.6 2.6 15.4Z'),
  L('M6.2 10.6L8.4 7.6M10.4 9.6L11.8 6.4M14.6 9.2L15.6 6.6', { ko: true, w: 0.9 }),
  L('M7.4 16.4C8.4 19.4 10.4 20.6 13 20.8C14.2 19.6 14.8 17.6 15 15', { w: 0.6 }),
];

// tile with three dots
K.other = () => [B(rrect(3, 3, 18, 18, 4.4)), D(dots([[7.6, 12], [12, 12], [16.4, 12]], 1.5), { ko: true })];
