// Builds the self-contained comparison gallery.
// usage: FONT=.../BikeIcons.ttf DART=.../bike_icons.dart node gallery.mjs out.html
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { ORDER } from './icons.mjs';
import { STYLES, FAMILIES, symbol } from './render.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const out = process.argv[2];
const font = fs.readFileSync(process.env.FONT).toString('base64');
const dart = fs.readFileSync(process.env.DART, 'utf8');
const cur = Object.fromEntries([...dart.matchAll(/static const IconData (\w+) = IconData\(0x([0-9a-f]+)/g)].map((m) => [m[1], m[2]]));
cur.jersey = cur.equipment;

const labels = {
  frame: 'Frame', fork: 'Fork', shock: 'Shock', cockpit: 'Cockpit', stem: 'Stem', grip: 'Grip', headset: 'Headset',
  shifter: 'Shifter', bottomBracket: 'Bottom bracket', crank: 'Crank', derailleur: 'Derailleur', chainring: 'Chainring',
  casette: 'Cassette', chain: 'Chain', pedal: 'Pedal', shiftInnerCable: 'Shift cable', brakeCalliper: 'Brake caliper',
  brakeLever: 'Brake lever', brakePad: 'Brake pad', brakeDisc: 'Brake rotor', wheelFront: 'Front wheel',
  wheelRear: 'Rear wheel', tire: 'Tire', saddle: 'Saddle', seatpost: 'Seatpost', battery: 'Battery', motor: 'Motor',
  bearing: 'Bearing', jersey: 'Equipment', other: 'Other',
};
const cats = [
  ['Frame', ['frame']], ['Suspension', ['fork', 'shock']], ['Cockpit', ['cockpit', 'stem', 'grip', 'headset']],
  ['Drivetrain', ['shifter', 'bottomBracket', 'crank', 'derailleur', 'chainring', 'casette', 'chain', 'pedal', 'shiftInnerCable']],
  ['Brakes', ['brakeCalliper', 'brakeLever', 'brakePad', 'brakeDisc']], ['Wheels', ['wheelFront', 'wheelRear', 'tire']],
  ['Seating', ['saddle', 'seatpost']], ['Electronics', ['battery', 'motor']], ['Others', ['bearing', 'jersey', 'other']],
];

const sprite = STYLES.flatMap((st) => ORDER.map((n) => symbol(n, st))).join('');
const css = fs.readFileSync(path.join(here, 'gallery.css'), 'utf8').replace('__FONT__', font);
const js = fs.readFileSync(path.join(here, 'gallery.client.js'), 'utf8');
const data = {
  styles: STYLES.map(({ id, name, tags, ref, note, level, fam, famName, tile, layers }) => ({ id, name, tags, ref, note, level, fam, famName, tile, layers })),
  families: FAMILIES.map(({ id, name, note }) => ({ id, name, note })),
  order: ORDER, labels, cats, cur,
};

const html = `<!doctype html>
<html lang="en" data-theme="light">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Bike component icons — redesign candidates</title>
<link rel="stylesheet" href="https://fonts.googleapis.com/icon?family=Material+Icons">
<style>${css}</style>
</head>
<body>
<svg class="sprite" aria-hidden="true">${sprite}</svg>
<header><div class="bar">
  <h1>Bike component icons — redesign candidates<small>${STYLES.length} candidate sets in ${FAMILIES.length} drawing families × ${ORDER.length} icons · compared with BikeIcons v1.9</small></h1>
  <div class="ctl">Theme <span class="seg"><button data-theme-btn="light">Light</button><button data-theme-btn="dark">Dark</button></span></div>
  <div class="ctl">Size <input id="sz" type="range" min="16" max="64" step="2" value="24"><span id="szv" style="width:38px">24 px</span></div>
  <div class="ctl"><span class="seg"><button id="lbl">Labels</button></span></div>
  <a class="picks-btn" href="#picks">Picks · <span id="pickcount"></span></a>
</div></header>
<main>

<section id="why">
  <h2>What changed, and what “current” looks like</h2>
  <p class="lead">Round 2. The first round drew every part once and only changed the rendering, so all brake levers looked alike. Now each part is drawn up to four times, in four drawing families, and each family is rendered in two to six ways.</p>
  <div class="cols3">
    <div class="note"><h3>Fixed from round 1</h3><ul>
      <li><b>Frame:</b> the head tube is about half as long, in every family.</li>
      <li><b>Battery:</b> the bolt is drawn point-symmetric and centred on the cell.</li>
      <li><b>Brake caliper:</b> no rotor any more. Every family uses the v1.9 caliper outline (banjo, piston bulge, mounting tabs), scaled onto the 24 px grid.</li>
      <li><b>Too similar:</b> the same part is now a different picture per family, not only a different line weight.</li>
    </ul></div>
    <div class="note"><h3>Four drawing families</h3><ul>
      ${FAMILIES.map((x) => `<li><b>${x.name}.</b> ${x.note}</li>`).join('')}
    </ul></div>
    <div class="note"><h3>State of the art (2025/26)</h3><ul>
      <li><b>One geometry, many renderings.</b> Material Symbols has fill/weight/grade/optical-size axes; Phosphor has 6 weights incl. fill and duotone; Hugeicons has stroke/solid × rounded/sharp plus bulk/duotone; SF Symbols has monochrome/hierarchical/palette.</li>
      <li><b>Outline by default, filled = selected.</b> Same geometry, so the swap doesn’t jump.</li>
      <li><b>24 px grid, 2 px padding, 2 px stroke.</b> Optical sizes thin the stroke for 40–48 px.</li>
      <li><b>One colour for a font.</b> Sets tagged “2 glyph layers” (duotone, shaded, context, tile) need two stacked glyphs or SVG assets in Flutter.</li>
    </ul>
    <p class="src">Sources: <a href="https://developers.google.com/fonts/docs/material_symbols">Material Symbols guide</a> · <a href="https://material.io/design/iconography/system-icons.html">Material system icons</a> · <a href="https://github.com/phosphor-icons/homepage">Phosphor</a> · <a href="https://hugeicons.com/styles">Hugeicons styles</a> · <a href="https://developer.apple.com/design/human-interface-guidelines/sf-symbols">Apple HIG: SF Symbols</a> · <a href="https://adobe.design/ideas/how-to-design-effective-icons-part-2">Adobe: effective icons</a></p></div>
  </div>
</section>

<section id="candidates">
  <h2>Candidates</h2>
  <p class="lead">Grouped by drawing family. Inside a family the pictures stay the same and only the rendering changes; between families the picture changes (brake lever: v1.9 side view · rider’s view next to the grip · mounted and hanging forward · side view with depth). Judge at 18–24 px with the size slider, click any icon to inspect it at 18–96 px, ☆ shortlist the sets you like.</p>
  <div class="cards" id="cards"></div>
</section>

<section id="matrix">
  <h2>Side by side, per icon</h2>
  <p class="lead">Every part in every candidate at 24 px. Click a cell to pick that version for that part; mixing is allowed, though mixing families mixes drawing styles too.</p>
  <div class="scroll"><table class="mx" id="mx"></table></div>
</section>

<section id="lookalikes">
  <h2>Look-alike check</h2>
  <p class="lead">The parts that are easiest to confuse, next to each other at 18 and 24 px: front wheel · rear wheel · tire · rotor · chainring · cassette · bearing · caliper · shifter · brake lever · headset · bottom bracket.</p>
  <div class="family" id="family"></div>
</section>

<section id="inapp">
  <h2>In the app</h2>
  <p class="lead">A component list next to the default Material icons the app uses, in the light and dark theme (seed blueGrey 700). The chip and the nav bar show the <i>selected</i> state, which can use a second style (outline at rest, solid when selected, like Material’s FILL axis).</p>
  <div class="mock-ctl"><label>List style <select id="mock-style"></select></label><label>Selected state <select id="mock-sel"></select></label></div>
  <div class="phones" id="phones"></div>
</section>

<section id="picks">
  <h2>Your picks</h2>
  <p class="lead">Saved in this browser. Copy the summary and paste it back to Claude to turn the pick into the next BikeIcons font.</p>
  <div class="picks">
    <pre id="picks-text"></pre>
    <div style="display:flex;gap:8px"><button class="picks-btn" id="copy-picks">Copy summary</button><button class="star" id="reset-picks">Reset</button></div>
    <p class="src">Source: <code>docs/research/bike-icons/src/</code> (<code>classic.mjs</code>, <code>icons.mjs</code>, <code>bold.mjs</code>, <code>persp.mjs</code> = the four drawing families, <code>render.mjs</code> = renderings). A chosen style still has to be flattened for the font build (strokes and masks → filled outlines) before it replaces <code>BikeIcons.ttf</code>. The code points in <code>lib/icons/bike_icons.dart</code> can stay the same.</p>
  </div>
</section>
</main>

<dialog id="zoom"><div id="zoom-body"></div><div class="zoom-actions"><button id="zoom-copy">Copy SVG</button><button id="zoom-close">Close</button></div></dialog>
<div class="toast" id="toast" role="status"></div>
<script>window.DATA = ${JSON.stringify(data)};</script>
<script>${js}</script>
</body>
</html>`;
fs.writeFileSync(out, html);
console.log('wrote', out, (html.length / 1024).toFixed(0) + ' KB');
