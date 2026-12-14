// ExpiryGuard front end: plain JavaScript + Bootstrap. One generic list, one generic form, and one table of views.
const PAGE = 15;   // rows per page
// Tiny helpers: $ finds one element, esc makes text safe to put in HTML, today(n) is the date n days from now as YYYY-MM-DD.
const $ = (s, el = document) => el.querySelector(s);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const today = (add = 0) => new Date(Date.now() + add * 864e5 - new Date().getTimezoneOffset() * 6e4).toISOString().slice(0, 10);
let me = null;   // the signed-in user ({ id, name, role }), or null when logged out
const LOGO = '<svg class="brand-logo" width="26" height="26" viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="#fff"/><path d="M7 12.5l3.2 3.2L17 9" stroke="#0f766e" stroke-width="2.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';

// Calls the server. Throws an Error (with .status) when the server answers with an error, so every page handles errors the same way.
async function api(path, method = 'GET', body) {
  const r = await fetch(`/api/${path}`, { method, headers: { 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw Object.assign(new Error(data.error || 'Something went wrong.'), { status: r.status });
  return data;
}
// Shows a message at the top of the page for 6 seconds.
const flash = (text, type = 'danger') => {
  $('#msg').insertAdjacentHTML('beforeend', `<div class="alert alert-${type} alert-dismissible py-2 mb-2">${esc(text)}<button class="btn-close" data-bs-dismiss="alert"></button></div>`);
  setTimeout(() => $('#msg .alert')?.remove(), 6000);
};
// Wraps an event handler: a 401 (session ended) goes back to the login page, any other error becomes a message.
const guard = (fn) => async (...a) => { try { await fn(...a); } catch (e) { e.status === 401 ? showLogin() : flash(e.message); } };

// ---------- cell formats ----------
const RISK_CLASS = { Expired: 'dark', High: 'danger', Moderate: 'warning', Low: 'success' };
const fmt = {
  text: esc,
  risk: (v) => `<span class="badge text-bg-${RISK_CLASS[v]}">${v}</span>`,
  bool: (v) => (v ? 'Yes' : 'No'),
  days: (v) => (v == null ? '' : v < 0 ? `${-v} day${v === -1 ? '' : 's'} overdue` : v === 0 ? 'Today' : `${v} day${v === 1 ? '' : 's'}`),
  time: (v) => (v ? new Date(v).toLocaleString() : ''),
};

// ---------- views: what each page shows ----------
// Reusable filter definitions (dropdowns on the list pages).
const category = { key: 'category_id', all: 'All categories', from: 'categories', value: 'category_id', label: 'category_name', text: 'category_name' };
const risk = { key: 'risk', all: 'All risk levels', options: ['Expired', 'High', 'Moderate', 'Low'] };
const HIDE = 'd-none d-md-table-cell';   // columns hidden on phones so the table fits
const batchCols = [['product_name', 'Product'], ['category_name', 'Category', 'text', HIDE], ['quantity', 'Qty'], ['expiry_date', 'Expiry date', 'text', HIDE], ['days_left', 'Days left', 'days'], ['risk_level', 'Risk', 'risk']];
// The "Record action" button and its form, shared by the FEFO list and the Alerts page.
const recordAction = {
  label: 'Record action',
  form: { title: 'Record action', res: 'actions', fields: [
    { key: 'action_type', label: 'Action', type: 'select', options: ['Marked down', 'Removed from shelf', 'Discarded', 'Sold out'] },
    { key: 'quantity', label: 'Quantity', type: 'number' },
    { key: 'reason', label: 'Reason (required when removed or discarded)', type: 'textarea' }],
    values: (row) => ({ batch_id: row.batch_id, quantity: row.quantity }) },
};
// One entry per page. renderList and openForm read these tables, so a new page needs no new code.
const VIEWS = {
  dashboard: { title: 'Dashboard' },
  fefo: { title: 'FEFO List', note: 'First-expired, first-out: sell or display the batches at the top first.', res: 'fefo', cols: batchCols, filters: [category, risk], rowActions: [recordAction] },
  alerts: { title: 'Expiry Alerts', res: 'alerts', query: { acknowledged: false }, cols: [['product_name', 'Product'], ['quantity', 'Qty'], ['expiry_date', 'Expiry date'], ['days_left', 'Days left', 'days'], ['risk_level', 'Risk', 'risk'], ['created_at', 'Alert time', 'time']],
    rowActions: [{ label: 'Acknowledge', run: (row) => api(`alerts/${row.alert_id}`, 'PUT', {}) }, recordAction] },
  products: { title: 'Products', noun: 'product', res: 'products', id: 'product_id', search: true, filters: [category], crud: true,
    cols: [['product_name', 'Product'], ['category_name', 'Category', 'text', HIDE], ['unit', 'Unit', 'text', HIDE], ['batches_in_stock', 'Batches in stock'], ['is_active', 'Active', 'bool', HIDE]],
    fields: [{ key: 'product_name', label: 'Product name', type: 'text' }, { ...category, label: 'Category', type: 'select' }, { key: 'unit', label: 'Unit (piece, pack, bottle...)', type: 'text' }, { key: 'is_active', label: 'Active (still sold)', type: 'checkbox' }],
    defaults: { is_active: true, unit: 'piece' } },
  batches: { title: 'Stock Batches', noun: 'stock batch', res: 'batches', id: 'batch_id', search: true, crud: true, rowActions: [recordAction],
    filters: [category, risk, { key: 'status', all: 'Any status', options: ['In stock', 'Sold out', 'Removed'] }],
    cols: [...batchCols.slice(0, 3), ['date_received', 'Received', 'text', HIDE], ...batchCols.slice(3), ['status', 'Status', 'text', HIDE]],
    fields: [{ key: 'product_id', label: 'Product', type: 'search', from: 'products', value: 'product_id', text: 'product_name', sub: 'category_name' }, { key: 'quantity', label: 'Quantity', type: 'number' },
      { key: 'date_received', label: 'Date received', type: 'date' }, { key: 'expiry_date', label: 'Expiry date', type: 'date' }],
    defaults: () => ({ date_received: today() }) },
  reports: { title: 'Reports', owner: true, sections: [
    { title: 'Batches expiring between two dates', res: 'report_expiring', cols: batchCols, csv: 'expiring-batches',
      filters: [{ key: 'from', label: 'From', type: 'date', def: () => today() }, { key: 'to', label: 'To', type: 'date', def: () => today(30) }, category] },
    { title: 'Actions taken in the last 30 days', res: 'report_actions', query: { from: today(-30), to: today() }, cols: [['action_type', 'Action'], ['actions', 'Times'], ['units', 'Units']], csv: 'actions-taken' }] },
  categories: { title: 'Categories and Risk Thresholds', noun: 'category', owner: true, res: 'categories', id: 'category_id', crud: true,
    note: 'A batch is Moderate risk when its days left are at or below the Moderate number, and High risk at or below the High number.',
    cols: [['category_name', 'Category'], ['moderate_days', 'Moderate at (days left)'], ['high_days', 'High at (days left)'], ['products', 'Products']],
    fields: [{ key: 'category_name', label: 'Category name', type: 'text' }, { key: 'moderate_days', label: 'Moderate risk at or below (days left)', type: 'number' }, { key: 'high_days', label: 'High risk at or below (days left)', type: 'number' }] },
  users: { title: 'Users', noun: 'user', owner: true, res: 'users', id: 'user_id', crud: true,
    cols: [['username', 'Username'], ['full_name', 'Name'], ['role', 'Role'], ['status', 'Status']],
    fields: [{ key: 'username', label: 'Username', type: 'text' }, { key: 'full_name', label: 'Full name', type: 'text' }, { key: 'password', label: 'Password (8+ characters; leave empty to keep the old one)', type: 'password' },
      { key: 'role', label: 'Role', type: 'select', options: ['Employee', 'Owner'] }, { key: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
    defaults: { role: 'Employee', status: 'Active' } },
  activity: { title: 'Activity Log', owner: true, res: 'activity', cols: [['action_date', 'When', 'time'], ['product_name', 'Product'], ['action_type', 'Action'], ['quantity', 'Qty'], ['reason', 'Reason'], ['username', 'By']] },
  audit: { title: 'Audit Log', owner: true, res: 'audit', note: 'Written automatically by database triggers whenever products, categories, batches, or users change.',
    cols: [['changed_at', 'When', 'time'], ['table_name', 'Table'], ['operation', 'Operation'], ['record_id', 'Record'], ['username', 'By']] },
};

// ---------- generic form (used by Add, Edit, and Record action) ----------
// Choices for a select or picker: fixed options, or rows fetched from the server as [value, text, extra].
const optionList = async (f) => (f.options ? f.options.map((o) => [o, o]) : (await api(`${f.from}?limit=1000`)).map((r) => [r[f.value], r[f.text], r[f.sub]]));
const label = ([, t, sub]) => (sub ? `${t} (${sub})` : t);   // text shown in a picker: "Fresh Milk 1 L (Dairy and eggs)"
// A search box with a short clickable list (at most 8 matches), so nobody has to scroll a long drop-down.
// It is made from plain elements, so it looks and behaves the same on every phone and browser.
function picker(input, options) {
  const list = input.nextElementSibling;
  const show = () => {
    const q = input.value.trim().toLowerCase(), found = options.filter((o) => label(o).toLowerCase().includes(q)).slice(0, 8);
    list.innerHTML = found.length ? found.map((o) => `<button type="button" class="list-group-item list-group-item-action" data-val="${esc(o[0])}">${esc(o[1])}${o[2] ? ` <small class="text-muted">${esc(o[2])}</small>` : ''}</button>`).join('')
      : '<div class="list-group-item text-muted">No match. Try another word.</div>';
    list.classList.remove('d-none');
  };
  const choose = (button) => { const o = options.find((x) => String(x[0]) === button.dataset.val); input.dataset.val = o[0]; input.value = label(o); list.classList.add('d-none'); };
  input.onfocus = show;
  input.oninput = () => { input.dataset.val = ''; show(); };   // typing again clears the earlier choice
  input.onblur = () => list.classList.add('d-none');
  list.onmousedown = (e) => { const b = e.target.closest('button'); if (b) { e.preventDefault(); choose(b); } };   // mousedown, so it runs before the box loses focus
  input.onkeydown = (e) => {
    const open = !list.classList.contains('d-none'), first = list.querySelector('button');
    if (e.key === 'Enter' && open && first) { e.preventDefault(); choose(first); }
    else if (e.key === 'Escape' && open) { e.stopPropagation(); list.classList.add('d-none'); }
  };
}
// One form for everything: Add, Edit, Record action and Change password. `fields` says what to ask, `submit(data)` saves it.
async function openForm({ title, fields, values = {}, submit, done }) {
  const opts = await Promise.all(fields.map((f) => (f.type === 'select' || f.type === 'search' ? optionList(f) : null)));
  const input = (f, i) => {
    const v = values[f.key] ?? '', id = `f_${f.key}`;
    if (f.type === 'select') return `<select class="form-select" id="${id}">${opts[i].map(([val, t]) => `<option value="${esc(val)}" ${String(val) === String(v) ? 'selected' : ''}>${esc(t)}</option>`).join('')}</select>`;
    if (f.type === 'search') {   // type to search, then click a match (see picker below)
      const cur = opts[i].find(([val]) => String(val) === String(v));
      return `<div class="picker"><input class="form-control" id="${id}" placeholder="Start typing to search..." autocomplete="off" value="${esc(cur ? label(cur) : '')}" data-val="${esc(cur ? cur[0] : '')}"><div class="list-group picker-list d-none"></div></div><div class="form-text">Type part of the name, then click it in the list.</div>`;
    }
    if (f.type === 'textarea') return `<textarea class="form-control" id="${id}" rows="2">${esc(v)}</textarea>`;
    if (f.type === 'checkbox') return `<div class="form-check"><input class="form-check-input" type="checkbox" id="${id}" ${v ? 'checked' : ''}><label class="form-check-label" for="${id}">${esc(f.label)}</label></div>`;
    return `<input class="form-control" id="${id}" type="${f.type}" ${f.type === 'number' ? 'min="0" inputmode="numeric"' : ''} ${f.type === 'password' ? 'autocomplete="new-password"' : ''} value="${esc(f.type === 'password' ? '' : v)}">`;
  };
  $('#modal').innerHTML = `<div class="modal-dialog modal-dialog-centered modal-fullscreen-sm-down"><form class="modal-content">
    <div class="modal-header"><h5 class="modal-title">${esc(title)}</h5><button type="button" class="btn-close" data-bs-dismiss="modal"></button></div>
    <div class="modal-body"><div id="formErr"></div>${fields.map((f, i) => `<div class="mb-3">${f.type === 'checkbox' ? '' : `<label class="form-label" for="f_${f.key}">${esc(f.label)}</label>`}${input(f, i)}</div>`).join('')}</div>
    <div class="modal-footer"><button type="button" class="btn btn-outline-secondary" data-bs-dismiss="modal">Cancel</button><button class="btn btn-primary">Save</button></div></form></div>`;
  fields.forEach((f, i) => f.type === 'search' && picker($(`#f_${f.key}`), opts[i]));
  const modal = bootstrap.Modal.getOrCreateInstance($('#modal'));
  $('#modal form').onsubmit = async (e) => {
    e.preventDefault();
    const data = { ...values };
    try {
      fields.forEach((f, i) => {
        const el = $(`#f_${f.key}`);
        if (f.type !== 'search') return (data[f.key] = f.type === 'checkbox' ? el.checked : el.value);
        // A clicked match wins. If the text was typed by hand, accept an exact name or the only partial match.
        const q = el.value.trim().toLowerCase(), m = opts[i].filter((o) => label(o).toLowerCase().includes(q));
        const picked = opts[i].find((o) => String(o[0]) === el.dataset.val && label(o).toLowerCase() === q);
        const hit = picked || m.find((o) => label(o).toLowerCase() === q) || (q && m.length === 1 ? m[0] : null);
        if (!hit) throw new Error(`Pick a ${f.label.toLowerCase()} from the list: type part of its name, then click it.`);
        data[f.key] = hit[0];
      });
      await submit(data); modal.hide(); flash('Saved.', 'success'); done(); }
    catch (err) { err.status === 401 ? (modal.hide(), showLogin()) : ($('#formErr').innerHTML = `<div class="alert alert-danger py-2">${esc(err.message)}</div>`); }
  };
  $('#modal').addEventListener('shown.bs.modal', () => $('#modal .modal-body input, #modal .modal-body select, #modal .modal-body textarea')?.focus(), { once: true });
  modal.show();
}

// Row buttons: one button when there is a single action, otherwise an "Actions" menu (keeps tables narrow on phones).
const menu = (i, acts, edit) => {
  const items = [...acts.map((a, j) => [`data-act="${i},${j}"`, a.label, '']), ...(edit ? [[`data-edit="${i}"`, 'Edit', ''], [`data-del="${i}"`, 'Delete', 'text-danger']] : [])];
  if (items.length === 1) return `<button class="btn btn-sm btn-outline-primary" ${items[0][0]}>${items[0][1]}</button>`;
  return `<div class="dropdown"><button class="btn btn-sm btn-outline-primary dropdown-toggle" data-bs-toggle="dropdown">Actions</button><ul class="dropdown-menu dropdown-menu-end">${items.map(([d, t, c]) => `<li><button class="dropdown-item ${c}" ${d}>${t}</button></li>`).join('')}</ul></div>`;
};

// ---------- generic list: search, filters, table, buttons, paging, CSV ----------
// Draws one table for any view in VIEWS: search box, filters, rows, row buttons, paging and CSV export.
async function renderList(v, el, { compact = false } = {}) {
  const st = { q: '', page: 0, filters: Object.fromEntries((v.filters || []).filter((f) => f.def).map((f) => [f.key, f.def()])) };
  const canAdd = v.crud && v.fields;
  el.innerHTML = `${v.title && !compact ? `<h2 class="h5 mt-3">${esc(v.title)}</h2>` : ''}${v.note && !compact ? `<p class="text-muted small">${esc(v.note)}</p>` : ''}
    <div class="no-print ${compact ? 'd-none' : ''}"><div class="row g-2 mb-2 align-items-end" data-bar></div></div><div class="table-responsive bg-white border rounded"><table class="table table-hover align-middle mb-0"></table></div><div class="d-flex justify-content-between align-items-center mt-2 small no-print" data-foot></div>`;
  const bar = $('[data-bar]', el);
  const field = (f, i) => `<div class="col-6 col-md-auto">${f.type === 'date' ? `<label class="form-label small mb-0">${f.label}</label><input type="date" class="form-control" data-f="${f.key}" value="${esc(st.filters[f.key] || '')}">`
    : `<select class="form-select" data-f="${f.key}"><option value="">${f.all}</option>${(f.fetched || (f.options || []).map((o) => [o, o])).map(([val, t]) => `<option value="${esc(val)}">${esc(t)}</option>`).join('')}</select>`}</div>`;
  for (const f of v.filters || []) if (f.from) f.fetched = (await api(`${f.from}?limit=1000`)).map((r) => [r[f.value], r[f.label]]);
  bar.innerHTML = `${v.search ? '<div class="col-12 col-md-4"><input class="form-control" data-q placeholder="Search by product name"></div>' : ''}${(v.filters || []).map(field).join('')}
    <div class="col-auto ms-md-auto">${canAdd ? '<button class="btn btn-success me-1" data-add>+ Add</button>' : ''}<button class="btn btn-outline-secondary" data-csv>Export CSV</button> <button class="btn btn-outline-secondary d-none d-md-inline" onclick="print()">Print</button></div>`;
  let rows = [];
  const load = guard(async () => {   // fetch the current page of rows and redraw the table
    const qs = new URLSearchParams({ ...v.query, ...(v.search && { q: st.q }), ...st.filters });
    const paged = v.res !== 'categories' && v.res !== 'users' && v.res !== 'report_actions';
    if (paged) { qs.set('limit', compact ? 8 : PAGE); qs.set('offset', st.page * PAGE); }
    el.classList.add('loading');
    rows = await api(`${v.res}?${qs}`).finally(() => el.classList.remove('loading'));
    const edit = v.crud && v.fields, acts = v.rowActions || [];
    $('table', el).innerHTML = `<thead class="table-light"><tr>${v.cols.map((c) => `<th class="${c[3] || ''}">${c[1]}</th>`).join('')}${edit || acts.length ? '<th class="no-print"></th>' : ''}</tr></thead>
      <tbody>${rows.map((r, i) => `<tr class="${r.risk_level ? `risk-${r.risk_level}` : ''}">${v.cols.map(([k, , t = 'text', c = '']) => `<td class="${c}">${fmt[t](r[k])}</td>`).join('')}${edit || acts.length ? `<td class="text-end no-print">${menu(i, acts, edit)}</td>` : ''}</tr>`).join('') || `<tr><td colspan="9" class="text-center text-muted py-4">Nothing to show.</td></tr>`}</tbody>`;
    el.querySelectorAll('[data-bs-toggle=dropdown]').forEach((b) => new bootstrap.Dropdown(b, { popperConfig: { strategy: 'fixed' } }));   // menus stay visible inside the scrolling table
    const total = rows[0]?.total_count, from = st.page * PAGE;
    $('[data-foot]', el).innerHTML = paged && !compact && total ? `<span>${from + 1}–${from + rows.length} of ${total > 10000 ? '10,000+' : total}</span>
      <span><button class="btn btn-sm btn-outline-secondary" data-pg="-1" ${st.page ? '' : 'disabled'}>Previous</button> <button class="btn btn-sm btn-outline-secondary" data-pg="1" ${from + rows.length < total ? '' : 'disabled'}>Next</button></span>` : '';
  });
  const form = (title, vals, submit) => openForm({ title, fields: v.fields, values: vals, submit, done: load }).catch((e) => flash(e.message));
  el.onclick = guard(async (e) => {   // one click handler for every button in the list (found by its data- attribute)
    const b = e.target.closest('button'); if (!b) return;
    const d = b.dataset;
    if (d.pg) { st.page += Number(d.pg); load(); }
    else if (d.add !== undefined) form(`Add ${v.noun}`, typeof v.defaults === 'function' ? v.defaults() : v.defaults, (data) => api(v.res, 'POST', data));
    else if (d.edit) { const r = rows[d.edit]; form(`Edit ${v.noun}`, r, (data) => api(`${v.res}/${r[v.id]}`, 'PUT', data)); }
    else if (d.del) { const r = rows[d.del]; if (confirm('Delete this record?')) { await api(`${v.res}/${r[v.id]}`, 'DELETE'); flash('Deleted.', 'success'); load(); } }
    else if (d.act) {
      const [i, j] = d.act.split(','), r = rows[i], a = v.rowActions[j];
      if (a.run) { await a.run(r); flash('Done.', 'success'); load(); }
      else openForm({ title: a.form.title, fields: a.form.fields, values: a.form.values(r), submit: (data) => api(a.form.res, 'POST', data), done: load });
    } else if (d.csv !== undefined) {
      const csv = [v.cols.map((c) => c[1]), ...rows.map((r) => v.cols.map(([k]) => r[k]))].map((l) => l.map((x) => `"${String(x ?? '').replace(/"/g, '""')}"`).join(',')).join('\n');
      Object.assign(document.createElement('a'), { href: URL.createObjectURL(new Blob([csv], { type: 'text/csv' })), download: `${v.csv || v.res}.csv` }).click();
    }
  });
  el.onchange = el.oninput = (e) => {   // search waits 300 ms after typing stops; filters apply at once
    if (e.target.matches('[data-q]')) { clearTimeout(st.t); st.t = setTimeout(() => { st.q = e.target.value; st.page = 0; load(); }, 300); }
    else if (e.target.matches('[data-f]')) { st.filters[e.target.dataset.f] = e.target.value; st.page = 0; load(); }
  };
  load();
}

// ---------- pages ----------
// The dashboard: five counters plus the first rows of the FEFO list.
async function renderDashboard(el) {
  const d = await api('dashboard');
  const card = (n, label, c) => `<div class="col-6 col-lg"><div class="card h-100 border-start border-4 border-${c}"><div class="card-body"><div class="stat text-${c}">${Number(n).toLocaleString()}</div><div class="small text-muted">${label}</div></div></div></div>`;
  el.innerHTML = `<div class="row g-2 mb-3">${card(d.products, 'Products', 'primary')}${card(d.in_stock, 'Batches in stock', 'success')}${card(d.expired, 'Expired, still in stock', 'dark')}${card(d.high, 'High risk', 'danger')}${card(d.moderate, 'Moderate risk', 'warning')}</div>
    <h2 class="h5">Batches that need attention first</h2><div id="top"></div><a class="btn btn-primary mt-3" href="#fefo">Open the full FEFO list</a>`;
  renderList({ ...VIEWS.fefo, filters: [], title: '' }, $('#top'), { compact: true });
}
const NAV_LABEL = { alerts: 'Alerts', batches: 'Batches', categories: 'Categories', activity: 'Activity', audit: 'Audit' };   // short names for the menu
const NAV_ORDER = ['dashboard', 'fefo', 'alerts', 'batches', 'products', 'reports', 'categories', 'users', 'activity', 'audit'];
// Shows the page named in the address (#products, #fefo, ...). Non-owners cannot open owner pages.
const route = guard(async () => {
  const key = location.hash.slice(1) in VIEWS ? location.hash.slice(1) : 'dashboard', v = VIEWS[key];
  if (v.owner && me.role !== 'Owner') return flash('That page is for the store owner.');
  document.querySelectorAll('[data-nav]').forEach((a) => a.classList.toggle('active', a.dataset.nav === key));
  window.bootstrap?.Collapse.getInstance($('#nav'))?.hide();
  document.title = `${v.title} · ExpiryGuard`;
  const main = $('#main'); main.innerHTML = `<h1 class="h4 mb-3">${esc(v.title)}</h1>`;
  if (key === 'dashboard') await renderDashboard(main.appendChild(document.createElement('div')));
  else for (const s of v.sections || [v]) renderList({ ...s, title: v.sections ? s.title : '' }, main.appendChild(document.createElement('div')));
});
// The top bar and the page area after login. Owner-only pages are left out of the menu for employees.
function showApp() {
  const items = NAV_ORDER.filter((k) => !VIEWS[k].owner || me.role === 'Owner');
  $('#app').innerHTML = `<nav class="navbar navbar-expand-xl navbar-dark bg-primary"><div class="container-fluid">
      <a class="navbar-brand" href="#dashboard">${LOGO}ExpiryGuard <span class="badge text-bg-warning ms-1">Sample data</span></a>
      <button class="navbar-toggler" data-bs-toggle="collapse" data-bs-target="#nav"><span class="navbar-toggler-icon"></span></button>
      <div class="collapse navbar-collapse" id="nav"><ul class="navbar-nav me-auto">${items.map((k) => `<li class="nav-item"><a class="nav-link" data-nav="${k}" href="#${k}">${NAV_LABEL[k] || VIEWS[k].title}</a></li>`).join('')}</ul>
        <span class="navbar-text me-3 d-xl-none d-xxl-inline"><span class="d-none d-xxl-inline">${esc(me.name)} </span><span class="badge text-bg-light">${me.role}</span></span><button class="btn btn-outline-light btn-sm me-1" id="chpw" title="Change your password">Password</button><button class="btn btn-outline-light btn-sm" id="logout">Log out</button></div></div></nav>
    <main class="container-fluid py-3"><div id="msg" class="no-print"></div><div id="main"></div></main><div class="modal fade" id="modal" tabindex="-1"></div>`;
  $('#chpw').onclick = () => openForm({ title: 'Change your password', values: {}, done() {},
    fields: [{ key: 'current_password', label: 'Current password', type: 'password' }, { key: 'new_password', label: 'New password (8+ characters)', type: 'password' }, { key: 'confirm_password', label: 'Type the new password again', type: 'password' }],
    submit: async (d) => { if (d.new_password !== d.confirm_password) throw new Error('The two new passwords are not the same.'); await api(`password/${me.id}`, 'PUT', d); } }).catch((e) => flash(e.message));
  $('#logout').onclick = async () => { await api('logout', 'POST'); showLogin(); };
  route();
}
// The login page. Wrong passwords show the server's message (it also says when too many tries were made).
function showLogin() {
  me = null;
  document.title = 'Log in · ExpiryGuard';
  $('#app').innerHTML = `<div class="card login-card shadow-sm"><div class="card-body p-4"><div class="text-center login-logo">${LOGO}</div><h1 class="h3 text-primary text-center">ExpiryGuard</h1><p class="text-center text-muted small mb-4">Web-Based Expiry Risk Scoring and Alert System</p><div id="msg"></div>
    <form id="login"><label class="form-label">Username</label><input class="form-control mb-3" id="u" autocomplete="username" required><label class="form-label">Password</label><input class="form-control mb-2" id="p" type="password" autocomplete="current-password" required><div class="form-check mb-3"><input class="form-check-input" type="checkbox" id="showpw"><label class="form-check-label small" for="showpw">Show password</label></div><button class="btn btn-primary w-100">Log in</button></form></div></div>`;
  $('#showpw').onchange = (e) => ($('#p').type = e.target.checked ? 'text' : 'password');
  $('#login').onsubmit = async (e) => {
    e.preventDefault();
    try { me = await api('login', 'POST', { username: $('#u').value, password: $('#p').value }); showApp(); } catch (err) { flash(err.message); }
  };
}
window.addEventListener('hashchange', () => me && route());
api('me').then((u) => { me = u; showApp(); }).catch(showLogin);
