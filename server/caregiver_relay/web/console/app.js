// Trackie web console: what an organization's admins do at a desk.
// Plain JavaScript, no build step, no third-party code. Everything is drawn
// with DOM methods (no HTML strings are parsed), so names and reports people typed
// cannot inject markup. The API is the same one the phones use; the browser
// holds an HttpOnly session cookie and every request carries the
// X-Trackie-Console header the server requires for changes.
'use strict';

// ------------------------------------------------------------------ basics

const $ = (id) => document.getElementById(id);

/** Builds an element: h('div', {class: 'x', onclick: f}, 'text', child). */
function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs || {})) {
    if (value === null || value === undefined || value === false) continue;
    if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
    else if (key === 'class') el.className = value;
    else if (value === true) el.setAttribute(key, '');
    else el.setAttribute(key, String(value));
  }
  for (const child of children.flat(Infinity)) {
    if (child === null || child === undefined || child === false) continue;
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return el;
}

/** Replaces the page's content; takes the same children as h(). */
function show(...children) {
  $('main').replaceChildren(h('div', {}, ...children));
}

class ApiError extends Error {
  constructor(status, message, code) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function api(method, path, body, raw) {
  const headers = { 'X-Trackie-Console': '1' };
  const options = { method, headers, credentials: 'same-origin' };
  if (raw) {
    options.body = raw;
    headers['Content-Type'] = raw.type || 'application/octet-stream';
  } else if (body !== undefined) {
    options.body = JSON.stringify(body);
    headers['Content-Type'] = 'application/json';
  }
  let response;
  try {
    response = await fetch('/' + path, options);
  } catch (_) {
    throw new ApiError(0, 'Cannot reach the server. Check your connection.');
  }
  if (response.status === 204) return null;
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    if (response.status === 401 && state.account) signedOut();
    throw new ApiError(response.status, data.error || `HTTP ${response.status}`, data.code);
  }
  return data;
}

let toastTimer;
function toast(text, bad) {
  const el = $('toast');
  el.textContent = text;
  el.className = bad ? 'toast bad' : 'toast';
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.hidden = true; }, bad ? 6000 : 3000);
}

/** Runs an action; shows its error instead of throwing. */
async function attempt(action, done) {
  try {
    const result = await action();
    if (done) toast(done);
    return result;
  } catch (e) {
    toast(e.message || String(e), true);
    return undefined;
  }
}

const pad = (n) => String(n).padStart(2, '0');
const minuteText = (m) => `${pad(Math.floor(m / 60))}:${pad(m % 60)}`;
const parseMinute = (text) => {
  if (!text) return null;
  const [hh, mm] = text.split(':').map(Number);
  return hh * 60 + mm;
};
const todayIso = () => {
  const d = new Date();
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

function dueText(item) {
  if (!item.dueDate) return 'No date yet';
  const date = new Date(item.dueDate + 'T00:00:00');
  const day = date.toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric' });
  return item.dueMinute == null ? day : `${day} · ${minuteText(item.dueMinute)}`;
}

function when(iso) {
  if (!iso) return '';
  return new Date(iso).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
}

/** When the work was due: the end of its slot, or the end of the day. */
function deadline(a) {
  const d = new Date(a.dueDate + 'T00:00:00');
  if (a.dueMinute == null) d.setDate(d.getDate() + 1);
  else d.setMinutes(a.dueMinute + (a.durationMin || 30));
  return d;
}

const STATUS = {
  assigned: ['To do', ''],
  in_progress: ['Working on it', 'info'],
  submitted: ['Waiting for approval', 'warn'],
  approved: ['Approved', 'ok'],
  returned: ['Sent back', 'bad'],
  declined: ['Declined', 'bad'],
  cancelled: ['Cancelled', ''],
};
const OPEN = new Set(['assigned', 'in_progress', 'returned']);
const CLOSED = new Set(['approved', 'declined', 'cancelled']);

function statusBadge(status, overdue) {
  if (overdue && OPEN.has(status)) return h('span', { class: 'badge bad' }, 'Overdue');
  const [text, tone] = STATUS[status] || [status, ''];
  return h('span', { class: 'badge ' + tone }, text);
}

const isOverdue = (a) => OPEN.has(a.status) && deadline(a) < new Date();

const TASK_STATE = {
  unassigned: ['Needs people', 'warn'],
  assigned: ['In progress', 'info'],
  done: ['Done', 'ok'],
  cancelled: ['Cancelled', ''],
};

const ROLE = { owner: 'Owner', admin: 'Admin', member: 'Member' };

const REASONS = {
  bad_email: 'not an email address',
  already_member: 'already in the team',
  org_full: 'the team is full',
  bad_role: 'unknown role',
  owner_only: 'only the owner can add admins',
  already_assigned: 'already has this task',
};

// ------------------------------------------------------------------- state

const state = {
  account: null, // {id, email}
  orgs: [], // [{org, me}]
  orgId: localStorage.getItem('trackie.org'),
  org: null, // {org, me, members, departments}
  assignments: [],
  tasks: [],
  tab: location.hash.slice(1) || 'review',
};

const org = () => state.org.org;
const me = () => state.org.me;
const isOwner = () => me().role === 'owner';
const orgPath = (rest = '') => `v1/orgs/${encodeURIComponent(state.orgId)}${rest}`;
const memberById = (id) => state.org.members.find((m) => m.id === id);

// ----------------------------------------------------------------- dialogs

/**
 * Shows a form in a dialog. [build] returns its fields; [submit] gets the
 * form's FormData and may throw to keep the dialog open.
 */
function dialog({ title, build, submit, action = 'Save', danger = false }) {
  const el = $('dialog');
  el.replaceChildren();
  const error = h('p', { class: 'small', style: 'color: var(--bad)', hidden: true });
  const send = h('button', { type: 'submit', class: danger ? 'primary danger' : 'primary' }, action);
  const form = h('form', { method: 'dialog' },
    h('h2', {}, title),
    build(),
    error,
    h('div', { class: 'actions' },
      h('button', { type: 'button', onclick: () => el.close() }, 'Cancel'),
      send));
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    send.disabled = true;
    error.hidden = true;
    try {
      await submit(new FormData(form), form);
      el.close();
    } catch (e) {
      error.textContent = e.message || String(e);
      error.hidden = false;
    } finally {
      send.disabled = false;
    }
  });
  el.append(form);
  el.showModal();
  const first = form.querySelector('input:not([type=hidden]), textarea, select');
  if (first) first.focus();
}

function field(label, input, hint) {
  return h('label', { class: 'field' }, h('span', {}, label), input,
    hint ? h('small', { class: 'muted' }, hint) : null);
}

function confirmAction(title, text, action, run) {
  dialog({ title, action, danger: true, build: () => h('p', {}, text), submit: run });
}

// ----------------------------------------------------------------- sign in

function signedOut() {
  state.account = null;
  state.org = null;
  $('tabs').hidden = true;
  $('org-switch').replaceChildren();
  $('who').replaceChildren();
  showSignIn();
}

function showSignIn() {
  let email = '';
  const main = $('main');
  const emailInput = h('input', { type: 'email', name: 'email', required: true, autocomplete: 'email', placeholder: 'you@company.com' });
  const step1 = h('form', {},
    h('h1', {}, 'Sign in'),
    h('p', { class: 'muted' }, 'For the owners and admins of a Trackie team. We email you a 6-digit code; there is no password.'),
    field('Email', emailInput),
    h('div', { class: 'actions' }, h('button', { class: 'primary', type: 'submit' }, 'Send code')));
  step1.addEventListener('submit', async (event) => {
    event.preventDefault();
    email = emailInput.value.trim();
    const ok = await attempt(() => api('POST', 'v1/web/auth/email', { email, language: 'en' }));
    if (ok !== undefined) showCode();
  });
  main.replaceChildren(h('div', { class: 'center' }, h('div', { class: 'card' }, step1)));
  emailInput.focus();

  function showCode() {
    const codeInput = h('input', { name: 'code', inputmode: 'numeric', autocomplete: 'one-time-code', pattern: '[0-9]{6}', maxlength: 6, required: true, class: 'code' });
    const step2 = h('form', {},
      h('h1', {}, 'Check your email'),
      h('p', { class: 'muted' }, `We sent a code to ${email}. It works for 10 minutes.`),
      field('Code', codeInput),
      h('div', { class: 'actions' },
        h('button', { type: 'button', onclick: showSignIn }, 'Use a different email'),
        h('button', { class: 'primary', type: 'submit' }, 'Sign in')));
    step2.addEventListener('submit', async (event) => {
      event.preventDefault();
      const r = await attempt(() => api('POST', 'v1/web/auth/verify', { email, code: codeInput.value.trim() }));
      if (r) await start();
    });
    main.replaceChildren(h('div', { class: 'center' }, h('div', { class: 'card' }, step2)));
    codeInput.focus();
  }
}

async function signOut() {
  await attempt(() => api('POST', 'v1/web/auth/logout', {}));
  signedOut();
}

// ------------------------------------------------------------------- start

async function start() {
  let mine;
  try {
    mine = await api('GET', 'v1/me');
  } catch (e) {
    if (e.status === 401) return signedOut();
    show(h('p', { class: 'empty' }, e.message));
    return;
  }
  state.account = mine.account;
  state.orgs = mine.orgs || [];
  $('who').replaceChildren(
    h('span', {}, state.account.email),
    h('button', { class: 'small', onclick: signOut }, 'Sign out'));

  if (state.orgs.length === 0) return showCreateOrg();
  if (!state.orgs.some((o) => o.org.id === state.orgId)) {
    const admin = state.orgs.find((o) => o.me.role !== 'member');
    state.orgId = (admin || state.orgs[0]).org.id;
  }
  await openOrg(state.orgId);
}

function showCreateOrg() {
  $('tabs').hidden = true;
  const name = h('input', { name: 'name', required: true, maxlength: 80 });
  const you = h('input', { name: 'you', required: true, maxlength: 80 });
  const form = h('form', {},
    h('h1', {}, 'Create your team'),
    h('p', { class: 'muted' }, 'You are not in a team yet. Create one here and you become its owner, or ask your admin to add your email.'),
    field('Company or team name', name),
    field('Your name (shown to staff)', you),
    h('div', { class: 'actions' }, h('button', { class: 'primary', type: 'submit' }, 'Create team')));
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const r = await attempt(() => api('POST', 'v1/orgs', { name: name.value.trim(), displayName: you.value.trim(), language: 'en' }));
    if (r) {
      state.orgId = r.org.id;
      await start();
    }
  });
  show(h('div', { class: 'center' }, h('div', { class: 'card' }, form)));
}

async function openOrg(orgId) {
  state.orgId = orgId;
  localStorage.setItem('trackie.org', orgId);
  await refresh();
}

/** Fetches the organization, its tasks and assignments, then redraws. */
async function refresh() {
  try {
    state.org = await api('GET', orgPath());
  } catch (e) {
    if (e.status === 403 || e.status === 404) {
      localStorage.removeItem('trackie.org');
      return start();
    }
    toast(e.message, true);
    return;
  }
  drawHeader();
  if (me().role === 'member') {
    $('tabs').hidden = true;
    show(h('div', { class: 'center' }, h('div', { class: 'card' },
      h('h1', {}, org().name),
      h('p', {}, 'The console is for the team\'s owner and admins. Use the Trackie app on your phone for your tasks.'))));
    return;
  }
  const [assignments, tasks] = await Promise.all([
    api('GET', orgPath('/assignments?since=0')).catch(() => ({ assignments: [] })),
    api('GET', orgPath('/tasks?since=0')).catch(() => ({ tasks: [] })),
  ]);
  state.assignments = assignments.assignments;
  state.tasks = tasks.tasks;
  draw();
}

function drawHeader() {
  const o = org();
  const parts = [];
  if (o.hasLogo) parts.push(h('img', { src: `/${orgPath('/logo')}?v=${o.seq}`, alt: '' }));
  if (state.orgs.length > 1) {
    const select = h('select', { onchange: (e) => openOrg(e.target.value), 'aria-label': 'Team' },
      state.orgs.map((x) => h('option', { value: x.org.id, selected: x.org.id === state.orgId }, x.org.name)));
    parts.push(select);
  } else {
    parts.push(h('strong', {}, o.name));
  }
  parts.push(h('span', { class: 'badge' }, ROLE[me().role]));
  $('org-switch').replaceChildren(...parts);
}

// -------------------------------------------------------------------- tabs

const TABS = [
  ['review', 'To review', () => drawReview()],
  ['tasks', 'Task pool', () => drawTasks()],
  ['assignments', 'All assignments', () => drawAssignments()],
  ['people', 'People', () => drawPeople()],
  ['performance', 'Performance', () => drawPerformance()],
  ['org', 'Organization', () => drawOrg()],
  ['audit', 'Audit log', () => drawAudit()],
];

function draw() {
  if (!TABS.some(([id]) => id === state.tab)) state.tab = 'review';
  const toReview = state.assignments.filter((a) => a.status === 'submitted').length;
  const tabs = $('tabs');
  tabs.hidden = false;
  tabs.replaceChildren(...TABS.map(([id, label]) => h('button', {
    role: 'tab',
    'aria-selected': id === state.tab ? 'true' : 'false',
    onclick: () => {
      state.tab = id;
      history.replaceState(null, '', '#' + id);
      draw();
      refresh(); // fresh data for the tab, drawn again when it arrives
    },
  }, label, id === 'review' && toReview ? h('span', { class: 'count' }, toReview) : null)));
  TABS.find(([id]) => id === state.tab)[2]();
}

window.addEventListener('hashchange', () => {
  const tab = location.hash.slice(1);
  if (state.org && tab && tab !== state.tab) {
    state.tab = tab;
    draw();
    refresh();
  }
});

// While the console is open, pick up phones' changes every minute.
setInterval(() => {
  if (state.org && document.visibilityState === 'visible' && !$('dialog').open) refresh();
}, 60000);

// ------------------------------------------------------------- assignments

function assignmentCard(a, { review = false } = {}) {
  const checklist = a.checklist || [];
  const photos = a.photos || [];
  const actions = [];
  if (a.status === 'submitted') {
    actions.push(h('button', { onclick: () => sendBack(a) }, 'Send back'));
    actions.push(h('button', { class: 'primary', onclick: () => approve(a) }, 'Approve'));
  } else if (a.status === 'approved') {
    actions.push(h('button', { onclick: () => sendBack(a) }, 'Send back'));
  }
  if (!review && !CLOSED.has(a.status)) {
    actions.push(h('button', { class: 'danger', onclick: () => cancelAssignment(a) }, 'Cancel'));
  }
  if (a.status === 'cancelled' || a.status === 'declined') {
    actions.push(h('button', { onclick: () => reopen(a) }, 'Reopen'));
  }
  const quote = (label, text, bad) => text
    ? h('div', { class: bad ? 'quote bad' : 'quote' }, h('strong', {}, label + ': '), text)
    : null;
  return h('div', { class: 'card' },
    h('div', { class: 'row', style: 'align-items: baseline' },
      h('h3', {}, a.title, a.priority === 'high' ? h('span', { class: 'badge bad', style: 'margin-left: 6px' }, 'High') : null),
      h('div', { style: 'text-align: right; flex: 0' }, statusBadge(a.status, isOverdue(a)))),
    h('div', { class: 'muted small' },
      `${a.assigneeName}${a.department ? ' · ' + a.department : ''} · due ${dueText(a)}`,
      a.submittedAt ? ` · handed in ${when(a.submittedAt)}` : ''),
    a.notes ? h('p', { class: 'small' }, a.notes) : null,
    checklist.length ? h('ul', { class: 'checklist small' },
      checklist.map((i) => h('li', { class: i.done ? 'done' : '' }, i.text))) : null,
    quote('Report', a.report),
    a.status === 'returned' ? quote(`Sent back by ${a.reviewerName}`, a.reviewNote, true) : null,
    a.status === 'approved' && a.reviewNote ? quote(`${a.reviewerName}`, a.reviewNote) : null,
    a.status === 'declined' ? quote('Declined', a.note || '—', true) : null,
    photos.length ? h('div', { class: 'photos' }, photos.map((p) => {
      const src = `/${orgPath(`/assignments/${encodeURIComponent(a.id)}/photos/${encodeURIComponent(p.id)}`)}`;
      return h('a', { href: src, target: '_blank', rel: 'noopener' }, h('img', { src, alt: 'Proof photo', loading: 'lazy' }));
    })) : null,
    actions.length ? h('div', { class: 'actions' }, actions) : null);
}

async function setStatus(a, status, note) {
  await api('POST', orgPath(`/assignments/${encodeURIComponent(a.id)}/status`), { status, note });
  await refresh();
}

function approve(a) {
  dialog({
    title: `Approve “${a.title}”`,
    action: 'Approve',
    build: () => field('Comment for ' + a.assigneeName + ' (optional)', h('textarea', { name: 'note', maxlength: 1000 })),
    submit: (data) => setStatus(a, 'approved', data.get('note').trim() || undefined),
  });
}

function sendBack(a) {
  dialog({
    title: `Send back “${a.title}”`,
    action: 'Send back',
    build: () => field('What needs fixing?', h('textarea', { name: 'note', required: true, maxlength: 1000 })),
    submit: (data) => setStatus(a, 'returned', data.get('note').trim()),
  });
}

function cancelAssignment(a) {
  confirmAction('Cancel task', `Cancel “${a.title}” for ${a.assigneeName}? It disappears from their phone.`,
    'Cancel task', () => setStatus(a, 'cancelled'));
}

function reopen(a) {
  attempt(() => setStatus(a, 'assigned'), 'Reopened');
}

function drawReview() {
  const waiting = state.assignments
    .filter((a) => a.status === 'submitted')
    .sort((x, y) => (x.submittedAt || '').localeCompare(y.submittedAt || ''));
  const overdue = state.assignments.filter(isOverdue);
  show(
    h('h1', {}, 'To review'),
    waiting.length
      ? h('div', { class: 'cards' }, waiting.map((a) => assignmentCard(a, { review: true })))
      : h('p', { class: 'empty' }, 'Nothing is waiting for approval.'),
    overdue.length ? [
      h('h2', {}, `Overdue · ${overdue.length}`),
      h('div', { class: 'cards' }, overdue.map((a) => assignmentCard(a))),
    ] : null);
}

function drawAssignments() {
  const people = state.org.members;
  const statusSelect = h('select', { 'aria-label': 'Status' },
    h('option', { value: 'open' }, 'Open'),
    h('option', { value: 'submitted' }, 'Waiting for approval'),
    h('option', { value: 'closed' }, 'Finished'),
    h('option', { value: 'all' }, 'All'));
  const personSelect = h('select', { 'aria-label': 'Person' },
    h('option', { value: '' }, 'Everyone'),
    people.map((m) => h('option', { value: m.id }, m.name)));
  const search = h('input', { type: 'search', placeholder: 'Search', 'aria-label': 'Search' });
  const list = h('div', {});

  function fill() {
    const s = statusSelect.value;
    const who = personSelect.value;
    const q = search.value.trim().toLowerCase();
    const rows = state.assignments.filter((a) =>
      (s === 'all' || (s === 'open' && OPEN.has(a.status)) || (s === 'closed' && CLOSED.has(a.status)) || a.status === s) &&
      (!who || a.assigneeId === who) &&
      (!q || a.title.toLowerCase().includes(q) || (a.report || '').toLowerCase().includes(q)))
      .sort((x, y) => (x.dueDate + pad(x.dueMinute ?? 0)).localeCompare(y.dueDate + pad(y.dueMinute ?? 0)));
    list.replaceChildren(rows.length
      ? h('div', { class: 'cards' }, rows.map((a) => assignmentCard(a)))
      : h('p', { class: 'empty' }, 'No assignments match.'));
  }
  for (const el of [statusSelect, personSelect]) el.addEventListener('change', fill);
  search.addEventListener('input', fill);
  fill();
  show(
    h('h1', {}, 'All assignments'),
    h('div', { class: 'toolbar' }, statusSelect, personSelect, search),
    list);
}

// -------------------------------------------------------------- task pool

function drawTasks() {
  const filter = h('select', { 'aria-label': 'Show' },
    h('option', { value: 'active' }, 'Not done'),
    h('option', { value: 'unassigned' }, 'Needs people'),
    h('option', { value: 'done' }, 'Done'),
    h('option', { value: 'cancelled' }, 'Cancelled'),
    h('option', { value: 'all' }, 'All'));
  const body = h('tbody', {});

  function fill() {
    const f = filter.value;
    const rows = state.tasks.filter((t) =>
      f === 'all' || t.state === f || (f === 'active' && (t.state === 'unassigned' || t.state === 'assigned')))
      .sort((x, y) => (x.dueDate || '9999').localeCompare(y.dueDate || '9999'));
    body.replaceChildren(...(rows.length ? rows.map(taskRow) : [
      h('tr', {}, h('td', { colspan: 5, class: 'empty' }, 'No tasks here. Add the work your team needs to do.')),
    ]));
  }
  filter.addEventListener('change', fill);
  fill();

  show(
    h('h1', {}, 'Task pool'),
    h('p', { class: 'muted' }, 'List the work first, then assign people. Each person gets their own copy with their own checklist, report and approval; a task is done when everyone\'s work is approved.'),
    h('div', { class: 'toolbar' },
      filter,
      h('span', { class: 'grow' }),
      h('button', { onclick: addManyTasks }, 'Add many'),
      h('button', { class: 'primary', onclick: () => editTask(null) }, 'New task')),
    h('div', { class: 'table-wrap' }, h('table', {},
      h('thead', {}, h('tr', {},
        h('th', {}, 'Task'), h('th', {}, 'Due'), h('th', {}, 'People'),
        h('th', {}, 'State'), h('th', {}, ''))),
      body)));
}

function taskRow(t) {
  const [stateText, tone] = TASK_STATE[t.state] || [t.state, ''];
  const open = t.state !== 'cancelled';
  return h('tr', {},
    h('td', {},
      h('strong', {}, t.title),
      t.priority === 'high' ? h('span', { class: 'badge bad', style: 'margin-left: 6px' }, 'High') : null,
      h('div', { class: 'muted small' }, [t.department, t.checklist && t.checklist.length ? `${t.checklist.length} steps` : null].filter(Boolean).join(' · '))),
    h('td', { class: 'small' }, !t.dueDate && t.assignedCount ? 'Set per person' : dueText(t)),
    h('td', {},
      h('div', { class: 'small muted' }, `${t.assignedCount} of ${t.needed} · ${t.approvedCount} approved`),
      h('div', { class: 'chips' }, (t.people || []).map((p) => {
        const [, ptone] = STATUS[p.status] || ['', ''];
        return h('span', { class: 'badge ' + ptone, title: (STATUS[p.status] || [p.status])[0] }, p.name);
      }))),
    h('td', {}, h('span', { class: 'badge ' + tone }, stateText)),
    h('td', { style: 'white-space: nowrap' },
      open ? h('button', { class: 'small primary', onclick: () => assignTask(t) }, 'Assign') : null, ' ',
      open ? h('button', { class: 'small', onclick: () => editTask(t) }, 'Edit') : null, ' ',
      open ? h('button', { class: 'small danger', onclick: () => cancelTask(t) }, 'Cancel') : null));
}

function departmentInput(value) {
  const id = 'departments-list';
  return [
    h('input', { name: 'department', list: id, maxlength: 60, value: value || '' }),
    h('datalist', { id }, (state.org.departments || []).map((d) => h('option', { value: d }))),
  ];
}

function editTask(t) {
  const steps = (t && t.checklist) || [];
  dialog({
    title: t ? 'Edit task' : 'New task',
    action: t ? 'Save' : 'Add task',
    build: () => h('div', {},
      field('Title', h('input', { name: 'title', required: true, maxlength: 200, value: t ? t.title : '' })),
      field('Notes', h('textarea', { name: 'notes', maxlength: 1000 }, t && t.notes ? t.notes : '')),
      h('div', { class: 'row' },
        field('Date', h('input', { type: 'date', name: 'dueDate', value: t && t.dueDate ? t.dueDate : '' }), 'Leave empty to decide when assigning'),
        field('Time', h('input', { type: 'time', name: 'dueTime', value: t && t.dueMinute != null ? minuteText(t.dueMinute) : '' }), 'Empty: any time that day')),
      h('div', { class: 'row' },
        field('Minutes it takes', h('input', { type: 'number', name: 'durationMin', min: 5, max: 1440, value: t ? t.durationMin : 30 })),
        field('People needed', h('input', { type: 'number', name: 'needed', min: 1, max: 200, value: t ? t.needed : 1 })),
        field('Priority', h('select', { name: 'priority' },
          ['low', 'normal', 'high'].map((p) => h('option', { value: p, selected: (t ? t.priority : 'normal') === p }, p[0].toUpperCase() + p.slice(1)))))),
      field('Department', departmentInput(t && t.department)),
      field('Checklist', h('textarea', { name: 'checklist' }, steps.map((s) => s.text).join('\n')), 'One step per line')),
    submit: async (data) => {
      const lines = data.get('checklist').split('\n').map((s) => s.trim()).filter(Boolean);
      const dueDate = data.get('dueDate') || null;
      const body = {
        title: data.get('title').trim(),
        notes: data.get('notes').trim() || null,
        dueDate,
        dueMinute: dueDate ? parseMinute(data.get('dueTime')) : null,
        durationMin: Number(data.get('durationMin')) || 30,
        needed: Number(data.get('needed')) || 1,
        priority: data.get('priority'),
        department: data.get('department').trim() || null,
      };
      if (t) {
        // Steps that keep their text keep their id, and so their ticks.
        const byText = new Map(steps.map((s) => [s.text, s.id]));
        body.checklist = lines.map((text) => (byText.has(text) ? { id: byText.get(text), text } : { text }));
        await api('PATCH', orgPath(`/tasks/${encodeURIComponent(t.id)}`), body);
      } else {
        body.checklist = lines;
        await api('POST', orgPath('/tasks'), body);
      }
      await refresh();
      toast(t ? 'Saved' : 'Task added');
    },
  });
}

function addManyTasks() {
  dialog({
    title: 'Add many tasks',
    action: 'Add tasks',
    build: () => h('div', {},
      h('p', { class: 'muted small' }, 'One task per line. Add dates and people afterwards.'),
      field('Tasks', h('textarea', { name: 'titles', required: true, style: 'min-height: 200px' })),
      field('Department (optional)', departmentInput('')),
      field('Date (optional)', h('input', { type: 'date', name: 'dueDate' }))),
    submit: async (data) => {
      const titles = data.get('titles').split('\n').map((s) => s.trim()).filter(Boolean);
      if (!titles.length) throw new Error('Write at least one task.');
      const department = data.get('department').trim() || null;
      const dueDate = data.get('dueDate') || null;
      const r = await api('POST', orgPath('/tasks'), {
        tasks: titles.map((title) => ({ title, department, dueDate })),
      });
      await refresh();
      toast(`${r.tasks.length} tasks added`);
    },
  });
}

/** Checkboxes for people, grouped by department. */
function peoplePicker(exclude) {
  const groups = new Map();
  for (const m of state.org.members) {
    const key = m.department || '';
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(m);
  }
  const keys = [...groups.keys()].sort();
  return h('div', { class: 'pick' }, keys.map((key) => [
    key ? h('div', { class: 'dept' }, key) : null,
    groups.get(key).sort((a, b) => a.name.localeCompare(b.name)).map((m) => h('label', {},
      h('input', { type: 'checkbox', name: 'member', value: m.id, disabled: exclude.has(m.id) }),
      m.name,
      m.pending ? h('span', { class: 'badge' }, 'Invited') : null,
      exclude.has(m.id) ? h('span', { class: 'muted small' }, 'already on it') : null)),
  ]));
}

function assignTask(t) {
  const already = new Set((t.people || []).filter((p) => !CLOSED.has(p.status) || p.status === 'approved').map((p) => p.memberId));
  dialog({
    title: `Assign “${t.title}”`,
    action: 'Assign',
    build: () => h('div', {},
      h('p', { class: 'muted small' }, `${t.assignedCount} of ${t.needed} people on it.`),
      peoplePicker(already),
      h('div', { class: 'row' },
        field('Date', h('input', { type: 'date', name: 'dueDate', value: t.dueDate || todayIso(), required: !t.dueDate })),
        field('Time', h('input', { type: 'time', name: 'dueTime', value: t.dueMinute != null ? minuteText(t.dueMinute) : '' })))),
    submit: async (data) => {
      const memberIds = data.getAll('member');
      if (!memberIds.length) throw new Error('Pick at least one person.');
      const body = { memberIds };
      const date = data.get('dueDate');
      if (date && date !== t.dueDate) {
        body.dueDate = date;
        body.dueMinute = parseMinute(data.get('dueTime'));
      } else if (!t.dueDate) {
        throw new Error('Choose a date.');
      }
      const r = await api('POST', orgPath(`/tasks/${encodeURIComponent(t.id)}/assign`), body);
      await refresh();
      const skipped = (r.skipped || []).map((s) => `${(memberById(s.memberId) || {}).name || s.memberId}: ${REASONS[s.reason] || s.reason}`);
      toast(skipped.length ? `Assigned. Skipped ${skipped.join('; ')}` : 'Assigned', skipped.length > 0);
    },
  });
}

function cancelTask(t) {
  confirmAction('Cancel task', `Cancel “${t.title}”? Unfinished copies are removed from people's phones; approved work stays on their record.`,
    'Cancel task', async () => {
      await api('DELETE', orgPath(`/tasks/${encodeURIComponent(t.id)}`));
      await refresh();
    });
}

// ------------------------------------------------------------------ people

function drawPeople() {
  const members = [...state.org.members].sort((a, b) =>
    ['owner', 'admin', 'member'].indexOf(a.role) - ['owner', 'admin', 'member'].indexOf(b.role) ||
    a.name.localeCompare(b.name));
  show(
    h('h1', {}, 'People'),
    h('div', { class: 'toolbar' },
      h('span', { class: 'muted' }, `${members.length} people · invite code `, h('strong', {}, org().inviteCode || '—')),
      h('span', { class: 'grow' }),
      h('button', { class: 'primary', onclick: addPeople }, 'Add people')),
    h('div', { class: 'table-wrap' }, h('table', {},
      h('thead', {}, h('tr', {},
        h('th', {}, 'Name'), h('th', {}, 'Email'), h('th', {}, 'Role'), h('th', {}, 'Department'),
        h('th', {}, ''), h('th', {}, ''))),
      h('tbody', {}, members.map((m) => h('tr', {},
        h('td', {}, h('strong', {}, m.name), m.id === me().id ? h('span', { class: 'muted' }, ' (you)') : null),
        h('td', { class: 'small' }, m.email || ''),
        h('td', {}, h('span', { class: m.role === 'member' ? 'badge' : 'badge brand' }, ROLE[m.role])),
        h('td', { class: 'small' }, m.department || ''),
        h('td', {},
          m.pending ? h('span', { class: 'badge warn', title: 'Added by email; not signed in yet' }, 'Invited') : null, ' ',
          m.telegramLinked ? h('span', { class: 'badge info' }, 'Telegram') : null),
        h('td', { style: 'white-space: nowrap' }, personActions(m))))))));
}

function personActions(m) {
  const mine = m.id === me().id;
  const canEdit = m.role === 'member' || isOwner() || mine;
  const canRemove = !mine && m.role !== 'owner' && (m.role === 'member' || isOwner());
  return [
    canEdit ? h('button', { class: 'small', onclick: () => editPerson(m) }, 'Edit') : null, ' ',
    isOwner() && !mine && !m.pending ? h('button', { class: 'small', onclick: () => makeOwner(m) }, 'Make owner') : null, ' ',
    canRemove ? h('button', { class: 'small danger', onclick: () => removePerson(m) }, 'Remove') : null,
  ];
}

function editPerson(m) {
  const roleEditable = isOwner() && m.role !== 'owner';
  dialog({
    title: `Edit ${m.name}`,
    build: () => h('div', {},
      field('Name', h('input', { name: 'name', required: true, maxlength: 80, value: m.name })),
      field('Department', departmentInput(m.department)),
      roleEditable ? field('Role', h('select', { name: 'role' },
        h('option', { value: 'member', selected: m.role === 'member' }, 'Member: does their own tasks'),
        h('option', { value: 'admin', selected: m.role === 'admin' }, 'Admin: assigns and approves work'))) : null),
    submit: async (data) => {
      const body = { name: data.get('name').trim(), department: data.get('department').trim() || null };
      if (roleEditable) body.role = data.get('role');
      await api('PATCH', orgPath(`/members/${encodeURIComponent(m.id)}`), body);
      await refresh();
      toast('Saved');
    },
  });
}

function makeOwner(m) {
  confirmAction('Hand ownership over', `Make ${m.name} the owner? You stay on as an admin, and only they can then choose admins or delete the team.`,
    'Make owner', async () => {
      await api('POST', orgPath('/owner'), { memberId: m.id });
      await refresh();
    });
}

function removePerson(m) {
  confirmAction('Remove person', `Remove ${m.name}? Their open tasks are cancelled; their finished work stays in the record.`,
    'Remove', async () => {
      await api('DELETE', orgPath(`/members/${encodeURIComponent(m.id)}`));
      await refresh();
    });
}

function addPeople() {
  dialog({
    title: 'Add people',
    action: 'Add',
    build: () => h('div', {},
      h('p', { class: 'muted small' }, 'One person per line: email, name, department (optional). They join the team when they first sign in to the app with that email, and can be given tasks before then.'),
      field('People', h('textarea', { name: 'people', required: true, style: 'min-height: 180px', placeholder: 'abebe@company.com, Abebe Kebede, Store\nsara@company.com, Sara Tesfaye' })),
      isOwner() ? field('Role', h('select', { name: 'role' },
        h('option', { value: 'member' }, 'Member'),
        h('option', { value: 'admin' }, 'Admin'))) : null),
    submit: async (data) => {
      const role = data.get('role') || 'member';
      const people = data.get('people').split('\n').map((line) => line.trim()).filter(Boolean).map((line) => {
        const [email, name, department] = line.split(/[,\t;]/).map((s) => s.trim());
        return { email, name: name || email.split('@')[0], department: department || null, role };
      });
      if (!people.length) throw new Error('Write at least one person.');
      const r = await api('POST', orgPath('/people'), { people });
      await refresh();
      const skipped = r.skipped.map((s) => `${s.email}: ${REASONS[s.reason] || s.reason}`);
      toast(`${r.added.length} added${skipped.length ? '. Skipped ' + skipped.join('; ') : ''}`, skipped.length > 0);
    },
  });
}

// ------------------------------------------------------------- performance

function drawPerformance() {
  const period = h('select', { 'aria-label': 'Period' },
    h('option', { value: 7 }, 'Last 7 days'),
    h('option', { value: 30, selected: true }, 'Last 30 days'),
    h('option', { value: 90 }, 'Last 90 days'),
    h('option', { value: 365 }, 'Last 12 months'));
  const body = h('tbody', {});
  let rows = [];

  function fill() {
    rows = performance(Number(period.value));
    const pct = (v) => (v == null ? '—' : `${Math.round(v * 100)}%`);
    body.replaceChildren(...rows.map((s) => h('tr', {},
      h('td', {}, h('strong', {}, s.name), s.department ? h('div', { class: 'muted small' }, s.department) : null),
      h('td', { class: 'num' }, s.approved),
      h('td', { class: 'num' }, pct(s.completion)),
      h('td', { class: 'num' }, pct(s.onTimeRate)),
      h('td', { class: 'num' }, s.inReview),
      h('td', { class: 'num' }, s.overdue),
      h('td', { class: 'num' }, s.declined),
      h('td', { class: 'num' }, s.upcoming))));
  }
  period.addEventListener('change', fill);
  fill();

  show(
    h('h1', {}, 'Performance'),
    h('p', { class: 'muted' }, 'Tasks due in the period. Only approved work counts as done; on time means handed in by the due time (or by the end of the day without one).'),
    h('div', { class: 'toolbar' }, period, h('span', { class: 'grow' }),
      h('button', { onclick: () => downloadCsv(rows, period.value) }, 'Download CSV')),
    h('div', { class: 'table-wrap' }, h('table', {},
      h('thead', {}, h('tr', {},
        h('th', {}, 'Person'), h('th', { class: 'num' }, 'Approved'), h('th', { class: 'num' }, 'Completion'),
        h('th', { class: 'num' }, 'On time'), h('th', { class: 'num' }, 'In review'), h('th', { class: 'num' }, 'Overdue'),
        h('th', { class: 'num' }, 'Declined'), h('th', { class: 'num' }, 'Upcoming'))),
      body)));
}

/** Same rules as the app's team_stats.dart. */
function performance(days) {
  const now = new Date();
  const from = new Date(now.getFullYear(), now.getMonth(), now.getDate() - days + 1);
  const stats = new Map(state.org.members.map((m) => [m.id, {
    name: m.name, department: m.department, approved: 0, onTime: 0, inReview: 0,
    overdue: 0, declined: 0, upcoming: 0, total: 0,
  }]));
  for (const a of state.assignments) {
    if (a.status === 'cancelled') continue;
    if (new Date(a.dueDate + 'T00:00:00') < from) continue;
    if (!stats.has(a.assigneeId)) {
      stats.set(a.assigneeId, { name: a.assigneeName, approved: 0, onTime: 0, inReview: 0, overdue: 0, declined: 0, upcoming: 0, total: 0 });
    }
    const s = stats.get(a.assigneeId);
    s.total++;
    const due = deadline(a);
    if (a.status === 'approved') {
      s.approved++;
      if (!a.submittedAt || new Date(a.submittedAt) <= due) s.onTime++;
    } else if (a.status === 'submitted') s.inReview++;
    else if (a.status === 'declined') s.declined++;
    else if (due < now) s.overdue++;
    else s.upcoming++;
  }
  return [...stats.values()].map((s) => {
    const decided = s.total - s.upcoming - s.inReview;
    return { ...s, completion: decided ? s.approved / decided : null, onTimeRate: s.approved ? s.onTime / s.approved : null };
  }).sort((a, b) => b.approved - a.approved || (b.onTimeRate ?? -1) - (a.onTimeRate ?? -1) || a.name.localeCompare(b.name));
}

function downloadCsv(rows, days) {
  const cell = (v) => {
    const text = v == null ? '' : String(v);
    // Quote, and stop spreadsheets from running a cell as a formula.
    const safe = /^[=+\-@\t\r]/.test(text) ? `'${text}` : text;
    return `"${safe.replace(/"/g, '""')}"`;
  };
  const pct = (v) => (v == null ? '' : Math.round(v * 100));
  const lines = [
    ['Person', 'Department', 'Approved', 'Completion %', 'On time %', 'In review', 'Overdue', 'Declined', 'Upcoming'],
    ...rows.map((s) => [s.name, s.department, s.approved, pct(s.completion), pct(s.onTimeRate), s.inReview, s.overdue, s.declined, s.upcoming]),
  ].map((r) => r.map(cell).join(','));
  const blob = new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8' });
  const link = h('a', { href: URL.createObjectURL(blob), download: `trackie-performance-${days}d-${todayIso()}.csv` });
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}

// ------------------------------------------------------------ organization

function drawOrg() {
  const o = org();
  const input = (name, label, attrs) => field(label, h('input', { name, value: o[name] || '', ...attrs }));
  const form = h('form', { class: 'card' },
    h('h2', { style: 'margin-top: 0' }, 'Profile'),
    input('name', 'Name', { required: true, maxlength: 80 }),
    h('div', { class: 'row' },
      input('industry', 'Industry', { maxlength: 60, placeholder: 'Retail, school, clinic…' }),
      input('size', 'Size', { maxlength: 20, placeholder: '1–10, 11–50…' })),
    h('div', { class: 'row' },
      input('location', 'Location', { maxlength: 80, placeholder: 'Addis Ababa' }),
      input('website', 'Website', { maxlength: 200, type: 'url', placeholder: 'https://' })),
    h('div', { class: 'actions' }, h('button', { class: 'primary', type: 'submit' }, 'Save')));
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const data = new FormData(form);
    const body = {};
    for (const key of ['name', 'industry', 'size', 'location', 'website']) {
      const value = data.get(key).trim();
      body[key] = key === 'name' ? value : value || null;
    }
    const ok = await attempt(() => api('PATCH', orgPath(), body), 'Saved');
    if (ok !== undefined) await refresh();
  });

  const file = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp', hidden: true });
  file.addEventListener('change', async () => {
    const picked = file.files[0];
    if (!picked) return;
    const ok = await attempt(() => api('POST', orgPath('/logo'), undefined, picked), 'Logo updated');
    if (ok !== undefined) await refresh();
  });
  const logo = h('div', { class: 'card' },
    h('h2', { style: 'margin-top: 0' }, 'Logo'),
    o.hasLogo ? h('img', { src: `/${orgPath('/logo')}?v=${o.seq}`, alt: 'Logo', style: 'max-width: 160px; max-height: 160px; border-radius: 12px; display: block; margin-bottom: 10px' }) : h('p', { class: 'muted' }, 'No logo yet.'),
    file,
    h('div', { class: 'toolbar' },
      h('button', { onclick: () => file.click() }, o.hasLogo ? 'Replace' : 'Upload'),
      o.hasLogo ? h('button', { class: 'danger', onclick: () => attempt(async () => { await api('DELETE', orgPath('/logo')); await refresh(); }, 'Logo removed') }, 'Remove') : null));

  const invite = h('div', { class: 'card' },
    h('h2', { style: 'margin-top: 0' }, 'Invite code'),
    h('p', { class: 'code' }, o.inviteCode || '—'),
    h('p', { class: 'muted small' }, 'Staff enter it in the app: Settings → Team → Join a team. Or add them by email under People.'),
    h('button', { onclick: () => confirmAction('New invite code', 'Make a new code? The old one stops working.', 'New code', async () => { await api('POST', orgPath('/invite'), {}); await refresh(); }) }, 'New code'));

  const danger = isOwner() ? h('div', { class: 'card' },
    h('h2', { style: 'margin-top: 0' }, 'Delete team'),
    h('p', { class: 'muted small' }, 'Deletes the team, its tasks, records and photos for everyone. Tasks already on phones stay there as personal tasks.'),
    h('button', { class: 'danger', onclick: deleteOrg }, 'Delete team…')) : null;

  show(
    h('h1', {}, 'Organization'),
    h('p', { class: 'muted' }, `Plan: ${o.plan} · created ${when(o.createdAt)}`),
    h('div', { class: 'cards' }, form, h('div', {}, logo, invite, danger)));
}

function deleteOrg() {
  const name = org().name;
  dialog({
    title: 'Delete team',
    action: 'Delete for everyone',
    danger: true,
    build: () => h('div', {},
      h('p', {}, 'This cannot be undone. Type the team\'s name to confirm.'),
      field('Name', h('input', { name: 'confirm', required: true, placeholder: name }))),
    submit: async (data) => {
      if (data.get('confirm').trim() !== name) throw new Error('The name does not match.');
      await api('DELETE', orgPath());
      localStorage.removeItem('trackie.org');
      await start();
    },
  });
}

// ------------------------------------------------------------------- audit

function drawAudit() {
  const body = h('tbody', {});
  const more = h('button', { hidden: true }, 'Load more');
  let next = null;

  async function load() {
    more.disabled = true;
    const r = await attempt(() => api('GET', orgPath(`/audit?limit=100${next ? '&before=' + next : ''}`)));
    more.disabled = false;
    if (!r) return;
    body.append(...r.entries.map((e) => h('tr', {},
      h('td', { class: 'small', style: 'white-space: nowrap' }, when(e.at)),
      h('td', {}, e.actorName || '—'),
      h('td', {}, actionText(e.action)),
      h('td', { class: 'small' }, e.summary || ''))));
    next = r.next;
    more.hidden = !next;
    if (!body.children.length) body.append(h('tr', {}, h('td', { colspan: 4, class: 'empty' }, 'Nothing yet.')));
  }
  more.addEventListener('click', load);
  load();

  show(
    h('h1', {}, 'Audit log'),
    h('p', { class: 'muted' }, 'What admins did, newest first. Kept for 400 days.'),
    h('div', { class: 'table-wrap' }, h('table', {},
      h('thead', {}, h('tr', {}, h('th', {}, 'When'), h('th', {}, 'Who'), h('th', {}, 'What'), h('th', {}, 'Details'))),
      body)),
    h('div', { class: 'actions' }, more));
}

/** 'assignment.approved' → 'Assignment approved'. */
function actionText(action) {
  const text = String(action || '').replace(/[._]/g, ' ');
  return text.charAt(0).toUpperCase() + text.slice(1);
}

// -------------------------------------------------------------------- go

start();
