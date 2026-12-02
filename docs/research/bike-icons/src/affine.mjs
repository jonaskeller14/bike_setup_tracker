// Applies an affine matrix to SVG path data, so projected geometry keeps a
// uniform stroke (a transform attribute would scale the stroke as well).
// Arcs are converted to cubic Béziers first; the output uses M, L, C and Z only.

const f = (n) => +n.toFixed(2);

// [a b c d e f] maps (x, y) to (a x + c y + e, b x + d y + f)
export const mat = {
  mul: (m, n) => [
    m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
    m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5],
  ],
  rot: (deg, cx = 0, cy = 0) => {
    const a = (deg * Math.PI) / 180, c = Math.cos(a), s = Math.sin(a);
    return [c, s, -s, c, cx - c * cx + s * cy, cy - s * cx - c * cy];
  },
  scale: (sx, sy, cx = 0, cy = 0) => [sx, 0, 0, sy, cx - sx * cx, cy - sy * cy],
};

// disc seen at an angle: squash across, then tilt
export const turn = (cx, cy, k, deg = 0) => mat.mul(mat.rot(deg, cx, cy), mat.scale(k, 1, cx, cy));

function arcToCubics(x1, y1, rx, ry, phi, fa, fs, x2, y2) {
  const rad = (phi * Math.PI) / 180, cp = Math.cos(rad), sp = Math.sin(rad);
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
  const x1p = cp * dx + sp * dy, y1p = -sp * dx + cp * dy;
  rx = Math.abs(rx); ry = Math.abs(ry);
  const lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
  if (lam > 1) { rx *= Math.sqrt(lam); ry *= Math.sqrt(lam); }
  const num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
  const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
  let co = Math.sqrt(Math.max(0, num / den));
  if (fa === fs) co = -co;
  const cxp = (co * rx * y1p) / ry, cyp = (-co * ry * x1p) / rx;
  const cx = cp * cxp - sp * cyp + (x1 + x2) / 2, cy = sp * cxp + cp * cyp + (y1 + y2) / 2;
  const ang = (ux, uy, vx, vy) => {
    const a = Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
    return a;
  };
  const t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
  let dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
  if (!fs && dt > 0) dt -= 2 * Math.PI;
  if (fs && dt < 0) dt += 2 * Math.PI;
  const n = Math.ceil(Math.abs(dt) / (Math.PI / 2) - 1e-9) || 1, step = dt / n;
  const k = (4 / 3) * Math.tan(step / 4);
  const pt = (t) => [cx + rx * Math.cos(t) * cp - ry * Math.sin(t) * sp, cy + rx * Math.cos(t) * sp + ry * Math.sin(t) * cp];
  const dpt = (t) => [-rx * Math.sin(t) * cp - ry * Math.cos(t) * sp, -rx * Math.sin(t) * sp + ry * Math.cos(t) * cp];
  const out = [];
  for (let i = 0; i < n; i++) {
    const a = t1 + i * step, b = a + step;
    const p0 = pt(a), p3 = pt(b), d0 = dpt(a), d3 = dpt(b);
    out.push([p0[0] + k * d0[0], p0[1] + k * d0[1], p3[0] - k * d3[0], p3[1] - k * d3[1], p3[0], p3[1]]);
  }
  return out;
}

export function xf(d, m) {
  const T = (x, y) => `${f(m[0] * x + m[2] * y + m[4])} ${f(m[1] * x + m[3] * y + m[5])}`;
  const tok = d.match(/[MmLlHhVvCcQqAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/g);
  let i = 0, cmd = '', x = 0, y = 0, sx = 0, sy = 0, out = '';
  const num = () => +tok[i++];
  while (i < tok.length) {
    if (/[A-Za-z]/.test(tok[i])) cmd = tok[i++];
    const rel = cmd === cmd.toLowerCase(), C = cmd.toUpperCase();
    const ox = rel ? x : 0, oy = rel ? y : 0;
    switch (C) {
      case 'M': x = ox + num(); y = oy + num(); sx = x; sy = y; out += `M${T(x, y)}`; cmd = rel ? 'l' : 'L'; break;
      case 'L': x = ox + num(); y = oy + num(); out += `L${T(x, y)}`; break;
      case 'H': x = (rel ? x : 0) + num(); out += `L${T(x, y)}`; break;
      case 'V': y = (rel ? y : 0) + num(); out += `L${T(x, y)}`; break;
      case 'C': {
        const a = [ox + num(), oy + num(), ox + num(), oy + num(), ox + num(), oy + num()];
        out += `C${T(a[0], a[1])} ${T(a[2], a[3])} ${T(a[4], a[5])}`; x = a[4]; y = a[5]; break;
      }
      case 'Q': {
        const qx = ox + num(), qy = oy + num(), ex = ox + num(), ey = oy + num();
        const c1 = [x + (2 / 3) * (qx - x), y + (2 / 3) * (qy - y)], c2 = [ex + (2 / 3) * (qx - ex), ey + (2 / 3) * (qy - ey)];
        out += `C${T(...c1)} ${T(...c2)} ${T(ex, ey)}`; x = ex; y = ey; break;
      }
      case 'A': {
        const rx = num(), ry = num(), phi = num(), fa = num(), fs = num(), ex = ox + num(), ey = oy + num();
        if (Math.abs(ex - x) < 1e-6 && Math.abs(ey - y) < 1e-6) break;
        for (const c of arcToCubics(x, y, rx, ry, phi, fa, fs, ex, ey)) out += `C${T(c[0], c[1])} ${T(c[2], c[3])} ${T(c[4], c[5])}`;
        x = ex; y = ey; break;
      }
      case 'Z': out += 'Z'; x = sx; y = sy; break;
      default: throw new Error(`unsupported path command ${cmd} in ${d.slice(0, 40)}`);
    }
  }
  return out;
}
