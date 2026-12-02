// Renders the tagged icon geometry in a given style. A style = one drawing
// family (what is drawn) x one rendering (how it is drawn).
import { ICONS, G } from './icons.mjs';
import { CLASSIC } from './classic.mjs';
import { BOLD } from './bold.mjs';
import { PERSP } from './persp.mjs';

const f = (n) => +n.toFixed(2);

export const FAMILIES = [
  { id: 'classic', name: 'Classic', set: CLASSIC,
    note: 'Keeps the viewpoints of v1.9: side-view brake lever and caliper, face-on cassette, horizontal battery, a pair of grips and of pedals. Redrawn on the 24 px grid with even 2 px strokes and less detail. Rear wheel = cog at the hub, front wheel = plain hub.' },
  { id: 'profile', name: 'Profile', set: ICONS,
    note: 'One recognition cue per part. Front wheel = wheel + fork leg, rear wheel = wheel + cog. Cassette in profile so it can’t be mistaken for the chainring. Bar parts seen from the rider. Single grip, single pedal.' },
  { id: 'bold', name: 'Bold', set: BOLD,
    note: 'Signage-style silhouettes, drawn solid first. Different ideas where they read faster: a small bike with the front or rear wheel picked out, coil shock, petal rotor, exploded headset, faceplate stem, helmet for equipment, “…” for other.' },
  { id: 'persp', name: '3/4', set: PERSP,
    note: 'Parts in perspective, like product shots: discs become ellipses, tubes become cylinders, flat parts get a thickness. Front wheel sits between the fork legs, rear wheel shows the cassette cone. Most illustrative; wants 24 px or more.' },
];
const FAM = Object.fromEntries(FAMILIES.map((x) => [x.id, x]));

// Each style = one candidate icon set.
export const STYLES = [
  { id: 'classic', fam: 'classic', name: 'Classic', level: 'std', sw: 2, mode: 'outline',
    tags: ['2 px', 'round'], ref: 'BikeIcons v1.9 · Material Symbols Outlined',
    note: 'The current set, cleaned up: same pictures, one stroke weight, aligned to the grid.' },
  { id: 'classicSolid', fam: 'classic', name: 'Classic Solid', level: 'std', sw: 2, mode: 'solid',
    tags: ['filled', 'knock-outs'], ref: 'Material Icons (filled)',
    note: 'The Classic pictures filled, details cut out. The selected-state partner of Classic.' },
  { id: 'outline', fam: 'profile', name: 'Profile', level: 'std', sw: 2, mode: 'outline',
    tags: ['2 px', 'round'], ref: 'Material Symbols Rounded (FILL 0) · Lucide',
    note: 'Same weight as Material icons (2 dp on 24 dp).' },
  { id: 'solid', fam: 'profile', name: 'Profile Solid', level: 'std', sw: 2, mode: 'solid',
    tags: ['filled', 'knock-outs'], ref: 'Material Icons (filled) · Phosphor Fill',
    note: 'Same footprint as Profile, shapes filled, inner details cut out. Matches the ~1,180 filled Material icons the app already uses.' },
  { id: 'sharp', fam: 'profile', name: 'Profile Sharp', level: 'std', sw: 2, mode: 'outline', sharp: true,
    tags: ['2 px', 'square caps', 'no radii'], ref: 'Material Symbols Sharp · Hugeicons Sharp',
    note: 'Matches the square/flat brand theme (#83): square caps, mitred joins, square corners.' },
  { id: 'duotone', fam: 'profile', name: 'Profile Duotone', level: 'std', sw: 2, mode: 'duo', layers: 2,
    tags: ['outline', '20 % tint'], ref: 'Phosphor Duotone · SF Symbols Hierarchical',
    note: 'Outline plus a 20 % tint of each body. Adds mass without losing line detail.' },
  { id: 'context', fam: 'profile', name: 'Profile Context', level: 'ctx', sw: 2, mode: 'outline', layers: 2,
    tags: ['outline', 'ghosted surroundings'], ref: 'SF Symbols Hierarchical · “in situ” icons',
    note: 'The part in full strength, the bit of bike it attaches to ghosted (bar for grips, saddle for the post, stays for the rear wheel).' },
  { id: 'detail', fam: 'profile', name: 'Profile Detailed', level: 'det', sw: 1.25, mode: 'outline',
    tags: ['1.25 px', 'for ≥ 40 px'], ref: 'Material optical size 48 · SF Symbols Ultralight',
    note: 'Extra detail (spokes, bolts, pulley teeth) for headers and empty states. Pair with another style for list sizes.' },
  { id: 'boldSolid', fam: 'bold', name: 'Bold', level: 'std', sw: 2, mode: 'solid', jg: 0,
    tags: ['filled', 'one silhouette'], ref: 'ISO 7001 pictograms · Material Icons',
    note: 'Heaviest set: one merged silhouette per part with a few cut-outs. Strongest at 18 px.' },
  { id: 'boldSharp', fam: 'bold', name: 'Bold Sharp', level: 'std', sw: 2, mode: 'solid', sharp: true, jg: 0,
    tags: ['filled', 'square'], ref: 'Material Icons Sharp',
    note: 'Bold silhouettes with square corners: the most graphic option for the square brand theme.' },
  { id: 'boldOutline', fam: 'bold', name: 'Bold Outline', level: 'std', sw: 2, mode: 'outline',
    tags: ['2 px', 'round'], ref: 'Phosphor Regular',
    note: 'The Bold pictures as outlines, for an outline-at-rest / bold-when-selected pair.' },
  { id: 'boldTile', fam: 'bold', name: 'Bold Tile', level: 'std', sw: 2, mode: 'solid', tile: true, jg: 0, layers: 2,
    tags: ['filled', 'tonal container'], ref: 'Material 3 list avatars · iOS Settings',
    note: 'Bold glyph on a square tonal tile. Gives lists a strong left column; tile colour could follow the category.' },
  { id: 'persp', fam: 'persp', name: '3/4', level: 'std', sw: 1.5, mode: 'outline',
    tags: ['1.5 px', 'perspective'], ref: 'Streamline · product-shot pictograms',
    note: 'Perspective line drawings. Lighter stroke so the extra edges stay apart.' },
  { id: 'perspShade', fam: 'persp', name: '3/4 Shaded', level: 'std', sw: 1.5, mode: 'duo', layers: 2,
    tags: ['1.5 px', 'shaded faces'], ref: 'SF Symbols Hierarchical · isometric icon sets',
    note: 'Top faces light, side faces dark: the 3D reading comes from tone, not extra lines.' },
  { id: 'perspSolid', fam: 'persp', name: '3/4 Solid', level: 'std', sw: 1.5, mode: 'solid',
    tags: ['filled', 'face seams'], ref: 'Material Icons (filled)',
    note: 'Filled, with hairline seams between the faces so the volume still reads in one colour.' },
].map((s) => ({ ...s, famName: FAM[s.fam].name }));

const GAP = 1.1; // occlusion gap in grid units, for parts crossing in front
const GAP_J = 0.7; // separation of joined parts in fill styles

function parts(name, st) {
  G.ROUND = st.sharp ? 0 : 1;
  const fn = FAM[st.fam].set[name] ?? ICONS[name];
  const all = fn({ lv: st.level, sw: st.sw, round: !st.sharp });
  const fill = st.mode !== 'outline';
  return all
    .filter((p) => (!p.ctx || st.level === 'ctx') && (!p.det || st.level === 'det') && (!p.so || st.mode === 'solid'))
    .map((p) => (fill && p.fa ? { ...p.fa, ...pick(p) } : p));
}
const pick = (p) => Object.fromEntries(['occ', 'acc', 'ctx', 'det', 'tf', 'ko', 'fw', 't'].filter((k) => k in p).map((k) => [k, p[k]]));

function strokeAttrs(st, w) {
  return `stroke-width="${f(w)}" stroke-linecap="${st.sharp ? 'square' : 'round'}" stroke-linejoin="${st.sharp ? 'miter' : 'round'}" stroke-miterlimit="3"`;
}

function partMarkup(p, st, w, uid) {
  const tf = p.tf ? ` transform="${p.tf}"` : '';
  const col = p.acc && st.accent ? 'var(--acc)' : 'currentColor';
  const sa = strokeAttrs(st, w);
  if (p.ctx) {
    // context is always a ghosted outline, so it never competes with the part
    const fillCtx = p.k === 'd' ? `fill="${col}"` : 'fill="none"';
    return `<path d="${p.d}"${tf} ${fillCtx} stroke="${p.k === 'd' ? 'none' : col}" ${sa} opacity=".32"/>`;
  }
  if (p.k === 'd') return `<path d="${p.d}"${tf} fill="${col}"/>`;
  if (p.k === 'l') return `<path d="${p.d}"${tf} fill="none" stroke="${col}" ${sa}/>`;
  switch (st.mode) {
    case 'solid':
      return `<path d="${p.d}"${tf} fill="${col}" fill-rule="evenodd" stroke="${col}" ${sa}/>`;
    case 'duo':
      return `<path d="${p.d}"${tf} fill="${col}" fill-opacity="${p.t ?? 0.2}" fill-rule="evenodd" stroke="${col}" ${sa}/>`;
    case 'bulk':
      return `<path d="${p.d}"${tf} fill="${col}" fill-rule="evenodd" stroke="${col}" ${sa} opacity=".4"/>`;
    default:
      return `<path d="${p.d}"${tf} fill="none" stroke="${col}" ${sa}/>`;
  }
}

const MASK_BOX = 'x="-8" y="-8" width="40" height="40"';

// Returns the inner markup of a 24x24 icon (defs + shapes).
export function renderIcon(name, st, uid) {
  const ps = parts(name, st);
  let defs = '', body = '', ko = '', n = 0;
  for (const p of ps) {
    const w = st.sw * (st.mode !== 'outline' && p.fw ? p.fw : p.w ?? 1);
    const tf = p.tf ? ` transform="${p.tf}"` : '';
    if (p.occ && body) {
      const id = `${uid}o${n++}`;
      const fillM = p.k === 'l' ? 'none' : '#000';
      // 'x' = part crosses in front (always a gap); otherwise it is a joint:
      // seamless in outline styles, a hairline separation in fill styles.
      const gap = p.occ === 'x' ? GAP : st.mode === 'outline' ? 0 : st.jg ?? GAP_J;
      defs += `<mask id="${id}" maskUnits="userSpaceOnUse" ${MASK_BOX}><rect ${MASK_BOX} fill="#fff"/>` +
        `<path d="${p.d}"${tf} fill="${fillM}" stroke="#000" ${strokeAttrs(st, w + 2 * gap)}/></mask>`;
      body = `<g mask="url(#${id})">${body}</g>`;
    }
    // Knock-outs cut through filled shapes: in solid styles, or always with ko: 'all'.
    if (p.ko && !p.ctx && (p.ko === 'all' || st.mode === 'solid')) {
      ko += p.k === 'd'
        ? `<path d="${p.d}"${tf} fill="#000"/>`
        : p.k === 'b'
          ? `<path d="${p.d}"${tf} fill="#000" stroke="#000" ${strokeAttrs(st, w)}/>`
          : `<path d="${p.d}"${tf} fill="none" stroke="#000" ${strokeAttrs(st, w)}/>`;
      continue;
    }
    body += partMarkup(p, st, w, uid);
  }
  if (ko) {
    const id = `${uid}k`;
    defs += `<mask id="${id}" maskUnits="userSpaceOnUse" ${MASK_BOX}><rect ${MASK_BOX} fill="#fff"/>${ko}</mask>`;
    body = `<g mask="url(#${id})">${body}</g>`;
  }
  if (st.tile) {
    body = `<rect width="24" height="24" rx="3" fill="var(--tile-bg)"/>` +
      `<g transform="translate(12 12) scale(.64) translate(-12 -12)" style="color:var(--tile-fg)">${body}</g>`;
  }
  return (defs ? `<defs>${defs}</defs>` : '') + body;
}

export function symbol(name, st) {
  const id = `${st.id}-${name}`;
  return `<symbol id="${id}" viewBox="0 0 24 24">${renderIcon(name, st, id)}</symbol>`;
}
