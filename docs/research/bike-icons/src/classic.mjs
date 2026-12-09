// "Classic" family: the viewpoints and ideas of BikeIcons v1.9, redrawn on the
// 24 px grid with even strokes and less detail. Same part tags as icons.mjs.
import { V19_brakeCalliper as CAL, V19_shifter as SHI, v19, v19c } from './v19.mjs';
import { circ, rrect, stadium, plate, gear, rays, dots, ringDots, ln, bolt, polar, P, B, L, D, ICONS } from './icons.mjs';

export const CLASSIC = {};
const C = CLASSIC;

// road-style diamond, straight top tube, short head tube
C.frame = () => {
  const R = [2.8, 15.6], Bb = [10.2, 16.6], T = [7.4, 4.8], S = [7.9, 7.6], H1 = [18.4, 7.6], H2 = [19.2, 10.8];
  return [
    L(ln(R, Bb, T) + ln(S, R) + ln(S, H1) + ln(Bb, H2)),
    L(ln(H1, H2), { w: 1.3, occ: true }),
    L(circ(...Bb, 1.6), { occ: true }),
  ];
};

// front view: tall steerer, crown, small arch joining the lowers
C.fork = () => [
  L(ln([12, 1.8], [12, 6]), { w: 0.9 }),
  L(ln([7.6, 8.4], [7.6, 12]) + ln([16.4, 8.4], [16.4, 12]), { w: 0.9 }),
  L('M9.4 14.2C9.4 12 14.6 12 14.6 14.2'),
  B(rrect(5.9, 11.4, 3.4, 10.4, 1.4), { occ: true }),
  B(rrect(14.7, 11.4, 3.4, 10.4, 1.4), { occ: true }),
  B(rrect(5.2, 5.8, 13.6, 2.6, 0.8), { occ: true }),
];

// air shock, eyelet rings, long air can at the top
C.shock = () => {
  const tf = 'rotate(45 12 12)';
  return [
    B(rrect(10.2, 13.6, 3.6, 5.6, 0.6), { tf }),
    B(rrect(8.8, 5, 6.4, 9, 1.6), { tf, occ: true }),
    L(ln([8.8, 11.6], [15.2, 11.6]), { tf, ko: true, w: 0.6 }),
    B(circ(12, 3.2, 2.1), { tf, occ: true }),
    B(circ(12, 20.8, 2.1), { tf, occ: true }),
    D(circ(12, 3.2, 0.8) + circ(12, 20.8, 0.8), { tf, ko: 'all' }),
  ];
};

// thin riser bar, grips as heavy bar ends, front view
C.cockpit = () => [
  L('M6.4 10.4C8.8 10.4 9.2 13 11 13H13C14.8 13 15.2 10.4 17.6 10.4', { w: 0.8 }),
  L(ln([2.2, 10.4], [6.6, 10.4]) + ln([17.4, 10.4], [21.8, 10.4]), { w: 1.6 }),
  L(ln([10.2, 11.8], [10.2, 14.4]) + ln([13.8, 11.8], [13.8, 14.4]), { w: 0.6 }),
];

// top view: split bar clamp above the steerer ring
C.stem = () => [
  B('M8 16V4.4Q8 3 9.4 3H10.8V11.4H13.2V3H14.6Q16 3 16 4.4V16Z'),
  B(circ(12, 17.4, 4), { occ: true }),
  L(circ(12, 17.4, 1.7), { ko: true }),
];

// a pair of lock-on grips
C.grip = () => {
  const one = (x, y) => [
    B(rrect(x + 1.6, y + 0.4, 9.2, 4.4, 1.2)),
    B(rrect(x, y - 0.2, 1.8, 5.6, 0.6), { occ: true }),
    B(rrect(x + 10.6, y - 0.2, 1.8, 5.6, 0.6), { occ: true }),
    L([3.6, 5.4, 7.2, 9].map((dx) => ln([x + dx, y + 1.6], [x + dx, y + 3.6])).join(''), { ko: true, w: 0.6 }),
  ];
  return [...one(2.4, 3.6), ...one(9.2, 15)];
};

// two separate cups, hourglass
C.headset = () => [
  B('M4.4 3.4H19.6V6L16.8 9.4H7.2L4.4 6Z'),
  B('M7.2 14.6H16.8L19.6 18V20.6H4.4V18Z'),
  L(ln([5, 6], [19, 6]) + ln([5, 18], [19, 18]), { ko: true, w: 0.6 }),
];

// the v1.9 trigger shifter
C.shifter = () => [
  L(SHI.paths.slice(1).map((d) => v19(d)).join(''), { w: 0.8 }),
  B(v19(SHI.paths[0]), { occ: true }),
];

// flanged cups with the shell tube between
C.bottomBracket = () => [
  L(ln([7.8, 9.8], [16.2, 9.8]) + ln([7.8, 14.2], [16.2, 14.2])),
  B(rrect(5.2, 8.2, 2.6, 7.6, 0.6), { occ: true }),
  B(rrect(16.2, 8.2, 2.6, 7.6, 0.6), { occ: true }),
  B(rrect(2.4, 6, 2.8, 12, 0.8), { occ: true }),
  B(rrect(18.8, 6, 2.8, 12, 0.8), { occ: true }),
];

// straight arm with a slot
C.crank = () => [
  B(stadium(6.6, 17.4, 17.4, 6.6, 6.2)),
  L(circ(17.4, 6.6, 1.6), { ko: true }),
  D(circ(6.6, 17.4, 1), { ko: true }),
  L(ln([9.6, 14.4], [14, 10]), { ko: true, w: 0.8 }),
];

// hanger knuckle on top, parallelogram, cage hanging down-left
C.derailleur = () => [
  B(stadium(10.4, 3.4, 10.4, 8.4, 3.4)),
  B('M9.2 7.4L16.8 9.6L16.2 13.6L8.6 11.4Z', { occ: true }),
  B(stadium(15.6, 13.4, 11.2, 19.8, 5.4), { occ: true }),
  D(dots([[15.6, 13.4], [11.2, 19.8]], 1.4), { ko: true }),
  D(circ(10.4, 3.6, 0.8), { ko: 'all' }),
];

// thin ring, long pointed teeth, five bolt holes
C.chainring = () => [
  B(gear(12, 12, 8.4, 10, 20, { frac: 0.5, tip: 0.2 }) + circ(12, 12, 7.8)),
  D(ringDots(12, 12, 8.1, 5, 0.45, -90), { ko: 'all' }),
];

// face-on: big toothed ring, small toothed ring, hub
C.casette = () => [
  B(gear(12, 12, 8.8, 9.9, 24, { frac: 0.5, tip: 0.5 }) + circ(12, 12, 7.9)),
  L(gear(12, 12, 4.4, 5.3, 14, { frac: 0.5, tip: 0.5 }), { w: 0.55 }),
  L(circ(12, 12, 1.9), { w: 0.6 }),
];

// two diagonal links, hollow rollers
C.chain = () => {
  const p = [[5, 19], [12, 12], [19, 5]];
  return [
    B(plate(...p[1], ...p[2], 3.4, 2.3)),
    B(plate(...p[0], ...p[1], 3.4, 2.3), { occ: 'x' }),
    L(dots(p, 1.1), { ko: true, w: 0.8 }),
  ];
};

// a pair of flat pedals with windows
C.pedal = () => {
  const one = (x, y) => [
    B(rrect(x - 3, y + 2.6, 3.4, 2.4, 0.6)),
    B(rrect(x, y, 10.2, 7.8, 2), { occ: true }),
    L(ln([x + 2.4, y + 2.6], [x + 7.8, y + 2.6]) + ln([x + 2.4, y + 5.2], [x + 7.8, y + 5.2]), { ko: true, w: 0.7 }),
  ];
  return [...one(11.2, 2.4), ...one(5.8, 13.8)];
};

C.shiftInnerCable = () => [
  L('M7 5.6V15.6A3 3 0 0 0 13 15.6V8.4A3 3 0 0 1 19 8.4V21.6'),
  D(rrect(5.2, 2.2, 3.6, 3.4, 0.4)),
];

// the v1.9 caliper: outline, three bolts, hose line
C.brakeCalliper = () => [
  B(v19(CAL.paths[0])),
  L(v19(CAL.paths[1]) + v19(CAL.paths[2]) + v19(CAL.paths[3]), { ko: true, w: 0.6 }),
  D(CAL.circles.map((x) => circ(...v19c(x))).join(''), { ko: true }),
];

// side view: reservoir, clamp with two bolts, long blade sweeping right
C.brakeLever = () => [
  L('M10.6 8.8C13.8 9.6 17.2 9.4 19.8 8.2C20.8 7.8 21.4 7 21.8 6', { w: 1.1 }),
  B(rrect(1.8, 6.4, 2.4, 2.6, 0.4)),
  B(rrect(3.6, 5, 8, 4.6, 1.4), { occ: true }),
  B(rrect(5.2, 8.4, 4.6, 10, 1.4), { occ: true }),
  D(dots([[7.5, 12.4], [7.5, 15.6]], 0.85), { ko: true }),
];

C.brakePad = (e) => ICONS.brakePad(e);

// drilled track (holes cut in every style), spiral arms
C.brakeDisc = () => {
  let arms = '';
  for (let i = 0; i < 7; i++) {
    const a = -90 + (i * 360) / 7;
    arms += `M${P(...polar(12, 12, 2.8, a))}Q${P(...polar(12, 12, 5.2, a + 6))} ${P(...polar(12, 12, 6.6, a + 42))}`;
  }
  return [
    B(circ(12, 12, 9.4) + circ(12, 12, 7.4)),
    D(ringDots(12, 12, 8.4, 14, 0.55), { ko: 'all' }),
    L(arms, { w: 0.8 }),
    L(circ(12, 12, 2.8)),
    D(circ(12, 12, 1), { ko: true }),
  ];
};

// spoked wheels: plain hub at the front, cassette at the back
C.wheelFront = () => [
  L(circ(12, 12, 9.1), { w: 1.15 }),
  L(rays(12, 12, 1.8, 9, 12, 0), { w: 0.55 }),
  B(circ(12, 12, 1.9)),
];
C.wheelRear = () => [
  L(circ(12, 12, 9.1), { w: 1.15 }),
  L(rays(12, 12, 4.4, 9, 12, 15), { w: 0.55 }),
  B(gear(12, 12, 3.2, 4.4, 10, { frac: 0.5 }), { occ: true }),
  D(circ(12, 12, 1.2), { ko: true, so: true }),
];

C.tire = () => [B(gear(12, 12, 8.9, 9.9, 30, { frac: 0.55, tip: 0.8 }) + circ(12, 12, 7.2))];

// 3/4 top view, nose up-right, centre groove
C.saddle = () => [
  B('M17.8 3.4C20 2.6 21.8 4.2 21 6.4C19.8 9.6 16.8 11.2 16.6 14.6C16.4 18.4 13.8 21.2 9.8 21.2C5.8 21.2 2.6 18.8 2.8 15.4C3 12.2 6.4 11.2 9.6 10.4C13 9.6 14.8 5 17.8 3.4Z'),
  L(ln([8.6, 16.6], [15.4, 8.6]), { ko: true, w: 0.9 }),
];

// rigid post with a rail clamp
C.seatpost = () => [
  B(rrect(10.6, 6, 2.8, 16, 0.6)),
  B(rrect(7, 3.2, 10, 2.8, 0.8), { occ: true }),
  L(ln([8.4, 1.6], [8.4, 3.2]) + ln([15.6, 1.6], [15.6, 3.2]), { w: 0.8 }),
];

// horizontal cell, dark window with the bolt cut out
C.battery = () => [
  B(rrect(2.4, 5.6, 17.2, 12.8, 2.4)),
  B(rrect(19.6, 9.6, 2.2, 4.8, 0.8), { occ: true }),
  D(rrect(5.2, 8.4, 11.6, 7.2, 0.6)),
  D(bolt(11, 12, 6, 3.8), { ko: 'all' }),
];

C.motor = (e) => ICONS.motor(e);

C.bearing = () => [
  B(circ(12, 12, 9.6) + circ(12, 12, 9)),
  B(circ(12, 12, 4.2) + circ(12, 12, 1.8)),
  D(ringDots(12, 12, 6.6, 8, 1.1)),
];

// short-sleeve jersey with raglan seams and zip
C.jersey = () => [
  B('M8.6 2.6L4.2 4.4Q2.8 5 2.6 6.6L2.2 11.2H6.2V20.4Q6.2 21.4 7.2 21.4H16.8Q17.8 21.4 17.8 20.4V11.2H21.8L21.4 6.6Q21.2 5 19.8 4.4L15.4 2.6Q14.6 5 12 5Q9.4 5 8.6 2.6Z'),
  L(ln([12, 5], [12, 21.4]) + ln([9.6, 4.4], [6.2, 9.6]) + ln([14.4, 4.4], [17.8, 9.6]), { ko: true, w: 0.7 }),
];

// exploded cube
C.other = () => [
  B('M12 2.8L19.6 6.4L12 10L4.4 6.4Z'),
  B('M3.4 8.4L11 12V21.2L3.4 17.6Z'),
  B('M13 12L20.6 8.4V17.6L13 21.2Z'),
];
