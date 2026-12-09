/* global DATA */
(() => {
  const $ = (s, r = document) => r.querySelector(s);
  const { styles, order, labels, cats, cur, families } = DATA;
  const ALL = [{ id: 'current', name: 'Current (v1.9)', tags: ['outline', 'mixed weights'], ref: 'BikeIcons.ttf as shipped', note: 'Traced from photos; stroke weight and optical size vary per glyph. Shown from the real font.', level: 'cur', fam: 'current' }, ...styles];
  const byId = Object.fromEntries(ALL.map((s) => [s.id, s]));
  const KEY = 'bike-icon-gallery-picks-v2';
  const state = Object.assign({ theme: 'light', size: 24, labels: true, starred: [], perIcon: {} }, JSON.parse(localStorage.getItem(KEY) || '{}'));
  if (location.hash === '#dark' || location.hash === '#light') state.theme = location.hash.slice(1);
  const save = () => localStorage.setItem(KEY, JSON.stringify(state));

  const icon = (sid, name, cls = 'i') =>
    sid === 'current'
      ? `<i class="cur" aria-hidden="true">&#x${cur[name]};</i>`
      : `<svg class="${cls}" viewBox="0 0 24 24" aria-hidden="true"><use href="#${sid}-${name}"/></svg>`;
  const famTag = (s) => (s.id === 'current' ? 'shipped font' : `${s.famName} drawing`);
  const layerTag = (s) => (s.layers === 2 ? '<span class="tag warn" title="Not a single-colour glyph: needs two stacked glyphs or SVG">2 glyph layers</span>' : '');

  // ---------- controls
  function applyTheme() {
    document.documentElement.dataset.theme = state.theme;
    document.querySelectorAll('[data-theme-btn]').forEach((b) => b.setAttribute('aria-pressed', b.dataset.themeBtn === state.theme));
  }
  function applySize() {
    document.documentElement.style.setProperty('--sz', state.size + 'px');
    $('#szv').textContent = state.size + ' px';
    $('#sz').value = state.size;
  }
  function applyLabels() {
    document.body.classList.toggle('nolabels', !state.labels);
    $('#lbl').setAttribute('aria-pressed', state.labels);
  }
  document.querySelectorAll('[data-theme-btn]').forEach((b) => b.addEventListener('click', () => { state.theme = b.dataset.themeBtn; save(); applyTheme(); }));
  $('#sz').addEventListener('input', (e) => { state.size = +e.target.value; save(); applySize(); });
  $('#lbl').addEventListener('click', () => { state.labels = !state.labels; save(); applyLabels(); });

  // ---------- candidate cards
  function renderCards() {
    let last = null;
    $('#cards').innerHTML = ALL.map((s, i) => {
      let h = '';
      if (s.fam !== last && s.id !== 'current') {
        const F = families.find((x) => x.id === s.fam);
        h = `<div class="fam-h"><h3>${F.name} drawing</h3><p>${F.note}</p></div>`;
      }
      last = s.fam;
      return h + `
      <article class="card${s.id === 'current' ? ' current' : ''}${state.starred.includes(s.id) ? ' picked' : ''}" id="card-${s.id}">
        <div class="card-h">
          <div class="num">${i === 0 ? '—' : String(i).padStart(2, '0')}</div>
          <div class="t">
            <h4>${s.name}</h4>
            <div class="tags"><span class="tag lv">${famTag(s)}</span>${layerTag(s)}${s.tags.map((t) => `<span class="tag">${t}</span>`).join('')}</div>
            <p>${s.note}</p>
            <p class="ref">Reference: ${s.ref}</p>
          </div>
          ${s.id === 'current' ? '' : `<button class="star" data-star="${s.id}" aria-pressed="${state.starred.includes(s.id)}">${state.starred.includes(s.id) ? '★ Shortlisted' : '☆ Shortlist'}</button>`}
        </div>
        <div class="grid">${order.map((n) => `<button class="cell" data-zoom="${s.id}|${n}" title="${labels[n]} — click to inspect">${icon(s.id, n)}<span class="l">${labels[n]}</span></button>`).join('')}</div>
      </article>`;
    }).join('');
  }

  // ---------- matrix
  function renderMatrix() {
    const groups = [];
    for (const s of ALL) {
      const g = groups[groups.length - 1];
      if (g && g.fam === s.fam) g.n++;
      else groups.push({ fam: s.fam, name: s.id === 'current' ? '' : s.famName, n: 1 });
    }
    const head0 = `<tr class="fg"><th></th>${groups.map((g) => `<th colspan="${g.n}">${g.name}</th>`).join('')}</tr>`;
    const head = `<tr><th></th>${ALL.map((s, i) => `<th title="${s.name}">${i === 0 ? 'Now' : String(i).padStart(2, '0')}<br><span style="font-weight:400;color:var(--muted)">${s.name.replace(/ /g, '<br>')}</span></th>`).join('')}</tr>`;
    let rows = '';
    for (const [cat, names] of cats) {
      names.forEach((n, j) => {
        const sel = state.perIcon[n];
        rows += `<tr class="${j === 0 ? 'cat' : ''}"><th>${labels[n]}<br><span style="font-weight:400;color:var(--muted);font-size:10px">${j === 0 ? cat : ''}</span></th>${ALL.map((s) =>
          `<td><button data-per="${n}|${s.id}" aria-pressed="${sel === s.id}" title="${labels[n]} · ${s.name}">${icon(s.id, n)}</button></td>`).join('')}</tr>`;
      });
    }
    $('#mx').innerHTML = `<thead>${head0}${head}</thead><tbody>${rows}</tbody>`;
  }

  // ---------- look-alike check
  const FAMILY = ['wheelFront', 'wheelRear', 'tire', 'brakeDisc', 'chainring', 'casette', 'bearing', 'brakeCalliper', 'shifter', 'brakeLever', 'headset', 'bottomBracket'];
  function renderFamily() {
    $('#family').innerHTML = ALL.map((s) => `
      <div class="fam-row">
        <div class="nm">${s.name}<small>${famTag(s)}</small></div>
        ${[18, 24].map((z) => `<div class="fam-set"><span class="sz">${z}</span>${FAMILY.map((n) => `<span title="${labels[n]}" style="display:inline-flex;width:${z}px;height:${z}px;font-size:${z}px">${icon(s.id, n).replace('class="i"', `class="i" width="${z}" height="${z}"`)}</span>`).join('')}</div>`).join('')}
        <span></span>
      </div>`).join('');
  }

  // ---------- in-app mock
  const MOCK = [
    ['Frame', [['frame', 'Frame', '29″ · size L · 2023']]],
    ['Suspension', [['fork', 'Fork', '160 mm · 92 psi · 8 clicks LSC'], ['shock', 'Shock', '230 × 62.5 · 30 % sag']]],
    ['Wheels', [['wheelFront', 'Front wheel', 'Alloy · 30 mm internal'], ['wheelRear', 'Rear wheel', 'Alloy · 12 × 148'], ['tire', 'Tire front', '29 × 2.5 · 21 psi']]],
    ['Drivetrain', [['casette', 'Cassette', '10–52 t · 1,240 km'], ['chain', 'Chain', '0.4 % wear · 1,240 km'], ['derailleur', 'Derailleur', '12-speed']]],
    ['Brakes', [['brakeCalliper', 'Brake caliper front', '4-piston'], ['brakePad', 'Brake pads front', 'Sintered · 2.1 mm left'], ['brakeDisc', 'Rotor front', '203 mm']]],
    ['Cockpit', [['stem', 'Stem', '40 mm'], ['grip', 'Grips', 'Lock-on']]],
  ];
  function phone(kind, sid, selSid) {
    const tile = byId[sid].tile;
    const list = MOCK.map(([g, items]) => `<div class="grp">${g}</div>` + items.map(([n, t, sub]) =>
      `<div class="li"><div class="lead${tile ? ' tilebox' : ''}">${icon(sid, n)}</div><div class="tx"><b>${t}</b><span>${sub}</span></div><i class="mi">chevron_right</i></div>`).join('')).join('');
    const chip = (n, t, on) => `<span class="chipx${on ? ' on' : ''}">${icon(on ? selSid : byId[sid].tile ? 'boldSolid' : sid, n)}${t}</span>`;
    return `<div class="phone ${kind}">
      <div class="ph-top"><i class="mi">arrow_back</i><b>Components</b><i class="mi">filter_list</i><i class="mi">more_vert</i></div>
      <div class="chips">${chip('fork', 'Suspension', true)}${chip('wheelRear', 'Wheels', false)}${chip('chain', 'Drivetrain', false)}</div>
      ${list}
      <div class="navb"><div><i class="mi">home</i>Home</div><div class="on"><span class="ind">${icon(selSid, 'frame')}</span>Components</div><div><i class="mi">tune</i>Setups</div><div><i class="mi">build</i>Tasks</div></div>
    </div>`;
  }
  function renderMock() {
    const a = $('#mock-style').value, b = $('#mock-sel').value;
    $('#phones').innerHTML = phone('light', a, b) + phone('dark', a, b);
  }
  function fillSelects() {
    const opts = (def) => ALL.map((s) => `<option value="${s.id}"${s.id === def ? ' selected' : ''}>${s.name}</option>`).join('');
    $('#mock-style').innerHTML = opts('outline');
    $('#mock-sel').innerHTML = opts('solid');
    $('#mock-style').addEventListener('change', renderMock);
    $('#mock-sel').addEventListener('change', renderMock);
  }

  // ---------- zoom dialog
  const dlg = $('#zoom');
  function standaloneSvg(sid, n, color = '#0a0a0a') {
    const sym = document.getElementById(`${sid}-${n}`);
    const inner = sym.innerHTML
      .replaceAll('var(--acc)', '#106681').replaceAll('var(--tile-bg)', '#bce9ff').replaceAll('var(--tile-fg)', '#004d63');
    return `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" color="${color}">${inner}</svg>`;
  }
  function openZoom(sid, n) {
    const s = byId[sid];
    const sizes = [18, 24, 32, 48, 96];
    const fig = (z) => `<figure><span class="zoom-grid" style="display:inline-flex;width:${z}px;height:${z}px;font-size:${z}px">${icon(sid, n).replace('class="i"', `class="i" width="${z}" height="${z}"`)}</span>${z}</figure>`;
    $('#zoom-body').innerHTML = `
      <div class="zoom-h"><h4>${labels[n]} · ${s.name}</h4><span class="tag lv">${famTag(s)}</span></div>
      <div class="zoom-pair"><div class="lt">${sizes.map(fig).join('')}</div><div class="dk">${sizes.map(fig).join('')}</div></div>
      <p style="color:var(--muted);font-size:12px;margin:0 0 12px">The same part in every candidate:</p>
      <div style="display:flex;gap:14px;flex-wrap:wrap;margin-bottom:16px">${ALL.map((o) => `<button class="cell" data-zoom="${o.id}|${n}" title="${o.name}" style="${o.id === sid ? 'outline:2px solid var(--pick)' : ''}">${icon(o.id, n).replace('class="i"', 'class="i" width="32" height="32"').replace('<i class="cur"', '<i class="cur" style="font-size:32px"')}<span class="l" style="font-size:9px">${o.name}</span></button>`).join('')}</div>`;
    $('#zoom-copy').hidden = sid === 'current';
    $('#zoom-copy').onclick = () => copy(standaloneSvg(sid, n), 'SVG copied');
    if (!dlg.open) dlg.showModal();
  }
  $('#zoom-close').addEventListener('click', () => dlg.close());
  dlg.addEventListener('click', (e) => { if (e.target === dlg) dlg.close(); });

  // ---------- picks
  function renderPicks() {
    const starred = state.starred.map((id) => byId[id]?.name).filter(Boolean);
    const per = Object.entries(state.perIcon).filter(([, v]) => v);
    const lines = [
      'Bike icon redesign — picks',
      '',
      `Shortlisted styles: ${starred.length ? starred.join(', ') : '(none yet — use ☆ Shortlist on a card)'}`,
      '',
      `Per-icon picks (${per.length}/${order.length}):`,
      ...(per.length ? order.filter((n) => state.perIcon[n]).map((n) => `- ${labels[n]}: ${byId[state.perIcon[n]].name}`) : ['- (none yet — click a cell in the side-by-side table)']),
    ];
    $('#picks-text').textContent = lines.join('\n');
    $('#pickcount').textContent = `${starred.length} styles · ${per.length} icons`;
  }
  function copy(text, msg) {
    const fallback = () => {
      const ta = document.createElement('textarea');
      ta.value = text;
      (dlg.open ? dlg : document.body).appendChild(ta);
      ta.select();
      const ok = document.execCommand('copy');
      ta.remove();
      toast(ok ? msg : 'Copy failed — select the text manually');
    };
    if (navigator.clipboard?.writeText) navigator.clipboard.writeText(text).then(() => toast(msg), fallback);
    else fallback();
  }
  function toast(msg) {
    const t = $('#toast'); t.textContent = msg; t.classList.add('on');
    clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove('on'), 1600);
  }
  $('#copy-picks').addEventListener('click', () => copy($('#picks-text').textContent, 'Picks copied'));
  $('#reset-picks').addEventListener('click', () => { state.starred = []; state.perIcon = {}; save(); renderCards(); renderMatrix(); renderPicks(); });

  document.addEventListener('click', (e) => {
    const st = e.target.closest('[data-star]');
    if (st) {
      const id = st.dataset.star;
      state.starred = state.starred.includes(id) ? state.starred.filter((x) => x !== id) : [...state.starred, id];
      save(); renderCards(); renderPicks(); return;
    }
    const pz = e.target.closest('[data-zoom]');
    if (pz) { const [sid, n] = pz.dataset.zoom.split('|'); openZoom(sid, n); return; }
    const pp = e.target.closest('[data-per]');
    if (pp) {
      const [n, sid] = pp.dataset.per.split('|');
      state.perIcon[n] = state.perIcon[n] === sid ? undefined : sid;
      save();
      document.querySelectorAll(`[data-per^="${n}|"]`).forEach((b) => b.setAttribute('aria-pressed', b.dataset.per === `${n}|${state.perIcon[n]}`));
      renderPicks();
    }
  });

  applyTheme(); applySize(); applyLabels();
  renderCards(); renderMatrix(); renderFamily(); fillSelects(); renderMock(); renderPicks();
})();
