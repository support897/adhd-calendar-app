/* Calendar v2: category-aware views, day filters, and touch/desktop task moves. */
const PACE_CATEGORIES = [
  { id: 'health', label: 'Health', color: '#E86F6F', words: ['doctor','dentist','medicine','meds','medication','tablet','gym','walk','run','yoga','therapist','physio','vet','appointment'] },
  { id: 'family', label: 'Family', color: '#F2A04B', words: ['mum','mom','dad','kids','family','birthday','school','pick up','pickup','visit','friend'] },
  { id: 'work', label: 'Work', color: '#5B6BD5', words: ['work','meeting','email','reply','report','client','boss','presentation','spreadsheet','call the office','team'] },
  { id: 'home', label: 'Home', color: '#35704E', words: ['clean','tidy','wash','laundry','kitchen','bedroom','bins','garden','cook','dishes','vacuum','mop'] },
  { id: 'money', label: 'Money', color: '#C9920E', words: ['pay','bill','invoice','bank','tax','rent','budget','quote','price','refund','electricity'] },
  { id: 'errands', label: 'Errands', color: '#20A39E', words: ['shop','groceries','buy','post office','pharmacy','petrol','fuel','drop off','collect','parcel'] },
  { id: 'rest', label: 'Rest', color: '#8E7CC3', words: ['rest','nap','read','bath','breathe','meditate','break','sit outside','wind down'] },
  { id: 'other', label: 'Other', color: '#7A8699', words: [] },
];
const PACE_REPEAT_FILTERS = [
  ['daily', 'Daily'], ['weekly', 'Weekly'], ['monthly', 'Monthly'], ['custom', 'Custom'], ['all', 'All']
];

function paceCategoryForTitle(title) {
  const text = ' ' + String(title || '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim() + ' ';
  for (const category of PACE_CATEGORIES) {
    if (category.id === 'other') continue;
    if (category.words.some(word => {
      const term = word.toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
      const plural = term.endsWith('y') ? term.slice(0, -1) + 'ies' : term + 's';
      return text.includes(' ' + term + ' ') || text.includes(' ' + plural + ' ');
    })) return category;
  }
  return PACE_CATEGORIES[PACE_CATEGORIES.length - 1];
}
function paceCategoryForTask(task) {
  const rawId = String(task && task.category || '').toLowerCase();
  const id = rawId === 'general' ? 'other' : rawId;
  const byId = PACE_CATEGORIES.find(item => item.id === id);
  if (byId) return byId;
  const guessed = paceCategoryForTitle(task && (task.t || task.title));
  if (guessed.id !== 'other') return guessed;
  const color = String(task && (task.c || task.color) || '').toLowerCase();
  const byColor = PACE_CATEGORIES.find(item => item.color.toLowerCase() === color);
  return byColor || guessed;
}
function paceSetCategoryOn(task, categoryId) {
  if (!task) return;
  const category = PACE_CATEGORIES.find(item => item.id === categoryId) || PACE_CATEGORIES[PACE_CATEGORIES.length - 1];
  task.category = category.id;
  task.c = category.color;
  if (Object.prototype.hasOwnProperty.call(task, 'color')) task.color = category.color;
}
function paceEnsureCategories() {
  let changed = false;
  const assign = task => {
    if (!task) return;
    const category = paceCategoryForTask(task);
    if (task.category !== category.id || task.c !== category.color) changed = true;
    task.category = category.id;
    task.c = category.color;
    if (Object.prototype.hasOwnProperty.call(task, 'color')) task.color = category.color;
  };
  (S.tasks || []).forEach(assign);
  if (S.cal && typeof S.cal === 'object') Object.keys(S.cal).forEach(key => {
    if (Array.isArray(S.cal[key])) S.cal[key].forEach(assign);
  });
  if (changed) save();
}
function paceTaskCategoryMarkup(task, dateKey) {
  const active = paceCategoryForTask(task).id;
  return `<div class="pace-category-pick"><div class="eyebrow">Category</div><div class="pace-cal-chips">${PACE_CATEGORIES.map(category => `<button class="pace-cal-chip ${active === category.id ? 'is-on' : ''}" style="--chip-color:${category.color}" data-pick-category="${category.id}" data-pick-task="${paceEsc(task.id || task.taskId || '')}" data-pick-date="${dateKey || ''}"><i></i>${category.label}</button>`).join('')}</div></div>`;
}
function paceEsc(value) {
  return String(value == null ? '' : value).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char]));
}
function paceYearFor(key) { return (calDateFromKey(key) || new Date()).getFullYear(); }
function paceRepeatRule(task) { return String(task && (task.repeat || task._nativeRepeat) || '').toLowerCase().trim(); }
function paceBaseDate(task) { return String(task && (task.date || task._nativeDate || task.instanceDate) || calTodayKey()); }
function paceRepeatKind(task) {
  const rule = paceRepeatRule(task);
  if (!rule) return 'once';
  if (rule === 'daily' || rule === 'every day' || rule === 'weekdays' || rule === 'every weekday' || rule === 'weekends' || rule === 'every weekend') return rule.includes('weekday') || rule.includes('weekend') ? 'weekly' : 'daily';
  if (rule === 'weekly' || rule === 'every week' || /^every (sun|mon|tue|wed|thu|fri|sat)(day)?$/.test(rule) || /^days\s*:/.test(rule)) return 'weekly';
  if (rule === 'monthly' || rule === 'every month') return 'monthly';
  if (/^every\s+\d+\s+(day|days)$/.test(rule)) return /^every\s+1\s+day$/.test(rule) ? 'daily' : 'custom';
  if (/^every\s+\d+\s+weeks?$/.test(rule)) return /^every\s+1\s+week$/.test(rule) ? 'weekly' : 'custom';
  if (/^every\s+\d+\s+months?$/.test(rule)) return /^every\s+1\s+month$/.test(rule) ? 'monthly' : 'custom';
  return 'custom';
}
function paceRepeatMatches(task, key) {
  const rule = paceRepeatRule(task), base = paceBaseDate(task);
  if (!rule) return key === base;
  if (key < base) return false;
  if (task && Array.isArray(task.skipDates) && task.skipDates.includes(key)) return false;
  if (window.PaceData && typeof PaceData.repeatMatches === 'function') {
    const input = Object.assign({}, task, { date: base, repeat: task.repeat || task._nativeRepeat || null });
    try { if (PaceData.repeatMatches(input, key)) return true; } catch (_) {}
  }
  if (rule === 'daily' || rule === 'every day') return true;
  if (rule === 'weekdays' || rule === 'every weekday') { const day = calDateFromKey(key).getDay(); return day > 0 && day < 6; }
  if (rule === 'weekends' || rule === 'every weekend') { const day = calDateFromKey(key).getDay(); return day === 0 || day === 6; }
  if (rule === 'weekly' || rule === 'every week') return calDateFromKey(key).getDay() === calDateFromKey(base).getDay();
  if (rule === 'monthly' || rule === 'every month') return calDateFromKey(key).getDate() === calDateFromKey(base).getDate();
  const every = /^every\s+(\d+)\s+(days?|weeks?|months?)(?:;|$)/.exec(rule);
  if (every) {
    const n = Math.max(1, +every[1]), unit = every[2], a = calDateFromKey(base), b = calDateFromKey(key);
    if (unit.startsWith('day')) return calDayOffset(key, base) % n === 0;
    if (unit.startsWith('week')) return Math.floor(calDayOffset(key, base) / 7) % n === 0 && a.getDay() === b.getDay();
    return (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth() >= 0 && ((b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth()) % n === 0 && b.getDate() === a.getDate();
  }
  const days = /^days\s*:\s*([0-7](?:\s*,\s*[0-7])*)/.exec(rule);
  if (days) { const day = calDateFromKey(key).getDay(), picks = days[1].split(',').map(Number); return picks.includes(day) || picks.includes(day || 7); }
  return false;
}
function paceRawTasksForDay(key) {
  const today = calTodayKey(), out = [], seen = new Set();
  const add = (raw, origin, index) => {
    if (!raw) return;
    const rule = paceRepeatRule(raw), base = paceBaseDate(raw);
    if (rule ? !paceRepeatMatches(raw, key) : base !== key) return;
    const id = String(raw.id || raw.taskId || `${origin}-${index}`), instanceId = `${id}@${key}`;
    if (seen.has(instanceId)) return;
    seen.add(instanceId);
    const category = paceCategoryForTask(raw);
    out.push(Object.assign({}, raw, {
      id, taskId: String(raw.taskId || id), instanceId, date: key,
      t: String(raw.t || raw.title || ''), ic: raw.ic || raw.icon || 'flag',
      at: Number(raw.at) || 0, m: Number(raw.m || raw.durationMin) || 25,
      c: category.color, category: category.id,
      done: !!raw.done, repeat: rule ? (raw.repeat || raw._nativeRepeat) : null,
      _origin: origin, _originIndex: index, _isRepeat: !!rule,
    }));
  };
  (Array.isArray(S.tasks) ? S.tasks : []).forEach((task, index) => add(task, 'tasks', index));
  const stored = S.cal && Array.isArray(S.cal[key]) ? S.cal[key] : null;
  if (stored) stored.forEach((task, index) => {
    const id = String(task && (task.id || task.taskId) || `${key}-${index}`);
    const taskId = String(task && task.taskId || id);
    if (seen.has(`${taskId}@${key}`)) return;
    const category = paceCategoryForTask(task);
    seen.add(`${taskId}@${key}`);
    out.push(Object.assign({}, task, {
      id, taskId, instanceId: String(task.instanceId || `${id}@${key}`), date: key,
      t: String(task.t || task.title || ''), ic: task.ic || task.icon || 'flag',
      at: Number(task.at) || 0, m: Number(task.m || task.durationMin) || 25,
      c: category.color, category: category.id, done: !!task.done,
      repeat: task.repeat || null, _origin: 'cal', _originIndex: index,
    }));
  });
  if (!out.length && key !== today && !(S.cal && Object.prototype.hasOwnProperty.call(S.cal, key))) {
    const offset = calDayOffset(key);
    EV.filter(event => event[0] === offset).forEach((event, index) => {
      const raw = { id: `demo-${offset}-${index}`, t: event[1], ic: event[5], at: event[2], m: event[3], c: event[4], fixed: 1, demo: 1 };
      const category = paceCategoryForTask(raw);
      out.push(Object.assign(raw, { taskId: raw.id, instanceId: `${raw.id}@${key}`, date: key, category: category.id, c: category.color, done: false, _origin: 'demo', _originIndex: index }));
    });
  }
  const explicitOrder = S.calOrder && S.calOrder[key] || {};
  out.forEach(item => {
    const storedOrder = explicitOrder[item.taskId] ?? item.dayOrder;
    if (Number.isFinite(Number(storedOrder))) item.dayOrder = Number(storedOrder);
  });
  return out.map((item, index) => Object.assign(item, { _stableIndex: index })).sort((a, b) => {
    const ao = Number.isFinite(Number(a.dayOrder)), bo = Number.isFinite(Number(b.dayOrder));
    if (ao && bo && Number(a.dayOrder) !== Number(b.dayOrder)) return Number(a.dayOrder) - Number(b.dayOrder);
    if (ao !== bo) return ao ? -1 : 1;
    if (a.at && b.at && a.at !== b.at) return a.at - b.at;
    if (a.at && !b.at) return -1;
    if (!a.at && b.at) return 1;
    return a._stableIndex - b._stableIndex;
  });
}
function paceVisibleTasksForDay(key) {
  const categoryFilter = S.calCategoryFilter || 'all', repeatFilter = S.calRepeatFilter || 'daily';
  return paceRawTasksForDay(key).filter(task => {
    if (categoryFilter !== 'all' && task.category !== categoryFilter) return false;
    const kind = paceRepeatKind(task);
    if (repeatFilter === 'all') return true;
    if (repeatFilter === 'daily') return kind === 'daily' || (!task._isRepeat && paceBaseDate(task) === key);
    if (repeatFilter === 'weekly') return kind === 'weekly';
    if (repeatFilter === 'monthly') return kind === 'monthly';
    return kind === 'custom';
  });
}
function calTasksOn(dateKey) { return paceRawTasksForDay(calDateKey(dateKey)); }
function ticker() {
  return '';
  const base = calWeekStartKey(S.sel), days = Array.from({ length: 7 }, (_, index) => calKeyOffset(index, base));
  return `<div class="row" style="justify-content:space-between;padding:6px 0 4px;border-top:1px solid var(--hair);border-bottom:1px solid var(--hair);margin-top:10px">${days.map(key => {
    const date = calDateFromKey(key), today = key === calTodayKey(), dots = paceVisibleDots(key);
    return `<button ${paceDateDropAttrs(key)} style="width:46px;text-align:center"><div style="font:700 11px var(--fu);color:var(--ink3)">${DOW[(date.getDay() + 6) % 7]}</div><div style="margin:4px auto;width:36px;height:36px;border-radius:50%;display:grid;place-items:center;font:700 18px var(--fu);${key === S.sel ? 'background:var(--ink);color:var(--bg)' : today ? 'box-shadow:inset 0 0 0 2px var(--accent)' : ''}">${date.getDate()}</div><div style="display:flex;justify-content:center;gap:3px;height:6px">${dots.map(color => `<i style="width:6px;height:5px;border-radius:3px;background:${color}"></i>`).join('')}</div></button>`;
  }).join('')}</div>`;
}
function dayEv(dateKey, p) {
  const key = calDateKey(dateKey);
  if (key === calTodayKey()) {
    const planById = new Map(((p && p.items) || []).map(task => [String(task.id), task]));
    return paceRawTasksForDay(key).map(task => {
      const planned = planById.get(String(task.taskId));
      const start = planned ? Number(planned.start) : Number(task.at) || 0;
      const mins = planned ? Number(planned.mins) : Number(task.m) || 25;
      return Object.assign({}, task, { start, mins, end: start + mins, today: true, done: !!S.done[task.taskId] || !!task.done, fixed: !!task.fixed });
    });
  }
  return paceRawTasksForDay(key).map(task => {
    const start = Number(task.at) || 0, mins = Number(task.m) || 25;
    return Object.assign({}, task, { start, mins, end: start + mins, today: false, done: !!task.done, fixed: !!task.fixed });
  });
}
function calDotsFor(key) { return [...new Set(paceVisibleTasksForDay(calDateKey(key)).map(task => task.c))].slice(0, 4); }
function calTitle() {
  const date = calDateFromKey(S.sel) || new Date();
  if (S.view === 'allyears') return 'All years';
  if (S.view === 'year') return String(date.getFullYear());
  if (S.view === 'day') return `${DAYN[date.getDay()]}, ${date.getDate()} ${MONTHN[date.getMonth()]} ${date.getFullYear()}`;
  if (S.view === 'week') return `Week of ${calDateLabel(calWeekStartKey(S.sel), false, true)}`;
  return `${MONTHN[date.getMonth()]} ${date.getFullYear()}`;
}
function calMove(delta) {
  const date = calDateFromKey(S.sel) || new Date(), day = date.getDate();
  if (S.view === 'day') date.setDate(date.getDate() + delta);
  else if (S.view === 'week') date.setDate(date.getDate() + delta * 7);
  else {
    date.setDate(1);
    if (S.view === 'year' || S.view === 'allyears') date.setFullYear(date.getFullYear() + delta);
    else date.setMonth(date.getMonth() + delta);
    date.setDate(Math.min(day, new Date(date.getFullYear(), date.getMonth() + 1, 0).getDate()));
  }
  S.sel = calDateKey(date); save(); render();
}
function calToday() { S.sel = calTodayKey(); S.view = 'day'; S.autoscroll = 1; save(); render(); }
function calSelectDay(key) {
  S.sel = calDateKey(key); S.view = 'day';
  const now = _eRealNow();
  S.autoscroll = calDayOffset(S.sel) === 0 && now >= 420 && now <= 1290 ? 1 : 0;
  save(); render();
}
function paceSetView(view) { S.view = view; save(); render(); }
function paceChooseYear(year) {
  const old = calDateFromKey(S.sel) || new Date(), month = old.getMonth(), day = Math.min(old.getDate(), new Date(year, month + 1, 0).getDate());
  S.sel = calDateKey(new Date(year, month, day)); S.view = 'year'; save(); render();
}
function paceVisibleDots(key) {
  return paceVisibleTasksForDay(key).map(task => task.c).filter((color, index, all) => all.indexOf(color) === index).slice(0, 4);
}
function paceDateDropAttrs(key) { return `data-pace-date="${paceEsc(key)}" data-date="${paceEsc(key)}"`; }
function paceDateCell(key, day, extraClass) {
  const selected = key === calDateKey(S.sel), today = key === calTodayKey(), dots = paceVisibleDots(key), count = paceVisibleTasksForDay(key).length;
  return `<button class="pace-cal-date ${extraClass || ''} ${selected ? 'is-selected' : ''} ${today ? 'is-today' : ''}" ${paceDateDropAttrs(key)} aria-label="${paceEsc(calDateLabel(key, false, true))}"><span class="pace-cal-daynum">${day}</span><span class="pace-cal-dots">${dots.map(color => `<i style="--dot-color:${color}"></i>`).join('')}</span>${count > 3 ? `<small>${count} tasks</small>` : ''}</button>`;
}
function paceMonthGrid(year, month, mini) {
  const first = new Date(year, month, 1), offset = first.getDay(), total = new Date(year, month + 1, 0).getDate(), cells = Math.ceil((offset + total) / 7) * 7;
  const weekheads = mini ? '' : `<div class="pace-cal-weekheads">${['S','M','T','W','T','F','S'].map(day => `<span>${day}</span>`).join('')}</div>`;
  let days = '';
  for (let index = 0; index < cells; index++) {
    const day = index - offset + 1;
    if (day < 1 || day > total) { days += '<span class="pace-cal-blank"></span>'; continue; }
    const key = calDateKey(new Date(year, month, day));
    days += paceDateCell(key, day, mini ? 'is-mini' : '');
  }
  return `${weekheads}<div class="pace-cal-month-days ${mini ? 'is-mini' : ''}">${days}</div>`;
}
function paceYearGrid() {
  const year = paceYearFor(S.sel), selected = calDateFromKey(S.sel) || new Date();
  return `<div class="pace-year-grid">${MONTHN.map((month, index) => `<section class="pace-mini-month"><button class="pace-mini-title" data-month="${index}" data-year="${year}">${month}</button>${paceMonthGrid(year, index, true)}</section>`).join('')}</div>`;
}
function paceWeekGrid() {
  const base = calWeekStartKey(S.sel), days = Array.from({ length: 7 }, (_, index) => calKeyOffset(index, base));
  return `<div class="pace-week-grid">${days.map(key => {
    const date = calDateFromKey(key), tasks = paceVisibleTasksForDay(key);
    return `<section class="pace-week-day" ${paceDateDropAttrs(key)}><button class="pace-week-date" data-pace-date="${key}"><span>${DOW[date.getDay() === 0 ? 6 : date.getDay() - 1]}</span><b>${date.getDate()}</b></button>${tasks.slice(0, 3).map(task => `<div class="pace-week-event" style="--task-color:${task.c}"><i></i>${paceEsc(task.t)}</div>`).join('')}${tasks.length > 3 ? `<small>+${tasks.length - 3}</small>` : ''}</section>`;
  }).join('')}</div>`;
}
function paceAllYears() {
  const current = new Date().getFullYear(), selected = paceYearFor(S.sel), years = Array.from({ length: 9 }, (_, index) => current - 3 + index);
  return `<div class="pace-years-strip">${years.map(year => `<button class="pace-year-pill ${year === selected ? 'is-on' : ''}" data-pace-year="${year}">${year}</button>`).join('')}</div><p class="sub pace-years-hint">Choose a year to see its days.</p>`;
}
function paceRepeatChips() {
  const active = S.calRepeatFilter || 'daily';
  return `<div class="pace-filter-group"><div class="pace-filter-label">Show</div><div class="pace-cal-chips">${PACE_REPEAT_FILTERS.map(([id, label]) => `<button class="pace-cal-chip ${active === id ? 'is-on' : ''}" data-repeat-filter="${id}">${label}</button>`).join('')}</div></div>`;
}
function paceCategoryChips() {
  const active = S.calCategoryFilter || 'all';
  return `<div class="pace-filter-group"><div class="pace-filter-label">Category</div><div class="pace-cal-chips"><button class="pace-cal-chip ${active === 'all' ? 'is-on' : ''}" data-category-filter="all">All</button>${PACE_CATEGORIES.filter(category => category.id !== 'other').map(category => `<button class="pace-cal-chip ${active === category.id ? 'is-on' : ''}" data-category-filter="${category.id}" style="--chip-color:${category.color}"><i></i>${category.label}</button>`).join('')}</div></div>`;
}
function paceTaskRow(task, key, index) {
  const time = Number(task.at) > 0 ? sm(Number(task.at)) : 'Any time';
  const category = PACE_CATEGORIES.find(item => item.id === task.category) || PACE_CATEGORIES[PACE_CATEGORIES.length - 1];
  return `<article class="pace-task-row ${task.done ? 'is-done' : ''}" draggable="true" data-pace-task="${paceEsc(task.taskId)}" data-pace-instance="${paceEsc(task.instanceId)}" data-pace-from="${paceEsc(key)}" style="--task-color:${category.color}" aria-label="Hold to move ${paceEsc(task.t)}"><span class="pace-drag-handle" aria-hidden="true">⋮⋮</span><span class="pace-task-dot"></span><span class="pace-task-copy"><b>${paceEsc(task.t)}</b><small>${category.label}${task.repeat ? ` · ${paceEsc(task.repeat)}` : ''}</small></span><span class="pace-task-time">${paceEsc(time)}</span><span class="pace-task-length">${dur(task.m)}</span></article>`;
}
function paceDayList(key) {
  const tasks = paceVisibleTasksForDay(key), date = calDateFromKey(key), title = key === calTodayKey() ? 'Today' : calDateLabel(key, false, true);
  return `<section class="pace-day-list"><div class="pace-day-list-head"><div><h3>${title}</h3><span>Daily tasks first · hold and drag to move</span></div><span class="pace-day-count">${tasks.length}</span></div>${tasks.length ? tasks.map((task, index) => paceTaskRow(task, key, index)).join('') : `<div class="pace-empty">No tasks here yet. Empty is okay.</div>`}</section>`;
}
function paceCalendarBody(p) {
  const date = calDateFromKey(S.sel) || new Date(), key = calDateKey(date), year = date.getFullYear(), month = date.getMonth();
  let grid = '';
  if (S.view === 'day') {
    grid = `<div class="pace-day-timeline" ${paceDateDropAttrs(key)}>${hourGrid(key, p)}</div>`;
  } else if (S.view === 'week') {
    grid = paceWeekGrid();
  } else if (S.view === 'month') {
    grid = `<div class="pace-month-grid">${paceMonthGrid(year, month, false)}</div>`;
  } else if (S.view === 'year') {
    grid = paceYearGrid();
  } else {
    grid = paceAllYears();
  }
  const yearStrip = S.view === 'year' ? `<div class="pace-years-strip pace-years-strip-small">${Array.from({ length: 9 }, (_, index) => new Date().getFullYear() - 3 + index).map(value => `<button class="pace-year-pill ${value === year ? 'is-on' : ''}" data-pace-year="${value}">${value}</button>`).join('')}</div>` : '';
  return `<div class="pace-calendar-body">${yearStrip}${grid}${paceCategoryChips()}${paceRepeatChips()}${paceDayList(key)}</div>`;
}
function paceRebuildTaskSheet(taskId, dateKey) {
  const raw = (S.tasks || []).find(item => String(item.id) === String(taskId));
  const stored = S.cal && Array.isArray(S.cal[dateKey]) ? S.cal[dateKey].find(item => String(item.id || item.taskId) === String(taskId)) : null;
  const task = raw || stored;
  if (!task) return;
  const category = paceCategoryForTask(task);
  task.category = category.id;
  task.c = category.color;
  if (raw) { closeSheets(); taskSheet(raw.id); return; }
  sheet(`<div class="eyebrow">${paceEsc(calDateLabel(dateKey, false, true))}</div><h2>${paceEsc(task.t || task.title || '')}</h2>${paceTaskCategoryMarkup(task, dateKey)}<button class="btn mt2" onclick="closeSheets()">Done</button>`);
}
function paceApplyCategory(taskId, categoryId, dateKey) {
  const task = (S.tasks || []).find(item => String(item.id) === String(taskId));
  let changed = false;
  if (task) { paceSetCategoryOn(task, categoryId); changed = true; }
  const rows = S.cal && Array.isArray(S.cal[dateKey]) ? S.cal[dateKey] : [];
  rows.forEach(item => {
    if (String(item.id || item.taskId) === String(taskId)) { paceSetCategoryOn(item, categoryId); changed = true; }
  });
  if (!changed) return;
  save(); closeSheets(); render();
}
function paceFindDayRecord(taskId, dateKey) {
  const task = (S.tasks || []).find(item => String(item.id) === String(taskId));
  if (task && (paceRepeatRule(task) ? paceRepeatMatches(task, dateKey) : paceBaseDate(task) === dateKey)) return task;
  const rows = S.cal && Array.isArray(S.cal[dateKey]) ? S.cal[dateKey] : [];
  return rows.find(item => String(item.taskId || item.id) === String(taskId)) || null;
}
function paceStoreRow(item, dateKey, order) {
  const category = PACE_CATEGORIES.find(entry => entry.id === item.category) || paceCategoryForTask(item);
  return {
    id: item.id, taskId: item.taskId || item.id, instanceId: item.instanceId || `${item.id}@${dateKey}`,
    t: item.t || item.title || '', title: item.title || item.t || '', ic: item.ic || item.icon || 'flag',
    at: Number(item.at) || 0, m: Number(item.m || item.durationMin) || 25,
    c: category.color, color: category.color, category: category.id, repeat: item.repeat || null,
    date: dateKey, done: !!item.done, fixed: !!item.fixed, dayOrder: order,
    skipDates: Array.isArray(item.skipDates) ? item.skipDates.slice() : [],
  };
}
function paceSetOrder(dateKey, instanceOrder) {
  S.cal = S.cal && typeof S.cal === 'object' ? S.cal : {};
  S.calOrder = S.calOrder && typeof S.calOrder === 'object' ? S.calOrder : {};
  const all = paceRawTasksForDay(dateKey), orderMap = new Map(instanceOrder.map((id, index) => [id, index]));
  S.calOrder[dateKey] = S.calOrder[dateKey] || {};
  all.forEach(item => {
    const order = orderMap.has(item.instanceId) ? orderMap.get(item.instanceId) : all.indexOf(item);
    S.calOrder[dateKey][item.taskId] = order;
    const raw = paceFindDayRecord(item.taskId, dateKey);
    if (raw) raw.dayOrder = order;
  });
  S.cal[dateKey] = all.map((item, index) => paceStoreRow(item, dateKey, orderMap.has(item.instanceId) ? orderMap.get(item.instanceId) : index));
  if (dateKey === calTodayKey()) {
    const rank = new Map(instanceOrder.map((id, index) => [id.split('@')[0], index]));
    S.tasks = (S.tasks || []).map((item, index) => Object.assign(item, { dayOrder: rank.has(String(item.id)) ? rank.get(String(item.id)) : item.dayOrder ?? instanceOrder.length + index }));
    S.tasks.sort((a, b) => Number(a.dayOrder) - Number(b.dayOrder));
  }
}
function paceRemoveCalRow(dateKey, ids) {
  const remove = new Set(ids.filter(Boolean).map(String));
  if (!Array.isArray(S.cal[dateKey])) return;
  S.cal[dateKey] = S.cal[dateKey].filter(row => ![row.id, row.taskId, row.originalTaskId].some(id => remove.has(String(id || ''))));
}
function pacePutCalRow(dateKey, row) {
  S.cal[dateKey] = Array.isArray(S.cal[dateKey]) ? S.cal[dateKey] : [];
  const replace = new Set([row.id, row.taskId, row.originalTaskId].filter(Boolean).map(String));
  S.cal[dateKey] = S.cal[dateKey].filter(existing => ![existing.id, existing.taskId, existing.originalTaskId].some(id => replace.has(String(id || ''))));
  S.cal[dateKey].push(row);
}
function paceMoveTask(taskId, instanceId, fromDate, toDate) {
  if (!taskId || !fromDate || !toDate) return;
  if (fromDate === toDate) return;
  const item = paceRawTasksForDay(fromDate).find(entry => entry.instanceId === instanceId) || paceRawTasksForDay(fromDate).find(entry => entry.taskId === taskId);
  if (!item) return;
  S.cal = S.cal && typeof S.cal === 'object' ? S.cal : {};
  const raw = paceFindDayRecord(item.taskId, fromDate);
  const repeated = !!(item.repeat || paceRepeatRule(raw));
  const copy = paceStoreRow(item, toDate, 0);
  paceRemoveCalRow(fromDate, [item.id, item.taskId]);
  if (repeated) {
    const source = raw || item;
    source.skipDates = Array.isArray(source.skipDates) ? source.skipDates.slice() : [];
    if (!source.skipDates.includes(fromDate)) source.skipDates.push(fromDate);
    copy.id = `${item.taskId}-moved-${toDate}`;
    copy.taskId = copy.id;
    copy.originalTaskId = item.taskId;
    copy.repeat = null;
    copy.oneOff = true;
    copy.movedFrom = fromDate;
    copy.date = toDate;
    pacePutCalRow(toDate, copy);
  } else if (raw && (S.tasks || []).includes(raw)) {
    raw.date = toDate;
    raw._nativeDate = toDate;
    raw.dayOrder = 0;
    pacePutCalRow(toDate, copy);
  } else {
    const sourceRows = Array.isArray(S.cal[fromDate]) ? S.cal[fromDate] : paceRawTasksForDay(fromDate).map(row => paceStoreRow(row, fromDate, 0));
    S.cal[fromDate] = sourceRows.filter(row => String(row.id || row.taskId) !== String(item.id) && String(row.taskId || row.id) !== String(item.taskId));
    pacePutCalRow(toDate, copy);
  }
  if (fromDate === calTodayKey() && repeated) {
    const basePlan = plan;
    if (!basePlan._paceMoveWrap) {
      const wrapped = function () {
        const result = basePlan.apply(this, arguments);
        const moved = new Set((S.tasks || []).filter(task => Array.isArray(task.skipDates) && task.skipDates.includes(calTodayKey())).map(task => String(task.id)));
        result.items = (result.items || []).filter(task => !moved.has(String(task.id)));
        return result;
      };
      wrapped._paceMoveWrap = true;
      plan = wrapped;
    }
  }
  save(); render(); toast('Moved to ' + calDateLabel(toDate, false, true));
}
function paceApplyDrop(payload, targetDate, targetInstance, after) {
  if (!payload || !payload.taskId || !targetDate) return;
  const from = payload.date;
  if (from !== targetDate) { paceMoveTask(payload.taskId, payload.instanceId, from, targetDate); return; }
  if (!targetInstance || payload.instanceId === targetInstance) return;
  const items = paceRawTasksForDay(from), fromAt = items.findIndex(item => item.instanceId === payload.instanceId), toAt = items.findIndex(item => item.instanceId === targetInstance);
  if (fromAt < 0 || toAt < 0) return;
  const [moved] = items.splice(fromAt, 1);
  let insertAt = items.findIndex(item => item.instanceId === targetInstance);
  if (after) insertAt += 1;
  items.splice(Math.max(0, insertAt), 0, moved);
  paceSetOrder(from, items.map(item => item.instanceId));
  save(); render();
}

const _paceOriginalCal = SC.cal;
if (!S._paceCalendarV2) {
  S.view = 'day';
  S.sel = calTodayKey();
  S.calRepeatFilter = 'daily';
  S.calCategoryFilter = 'all';
  S._paceCalendarV2 = 1;
  save();
}
SC.cal = function () {
  paceEnsureCategories();
  let html = _paceOriginalCal();
  html = html.replace(/<div class="seg" style="flex:1;padding:3px">[\s\S]*?<\/div>/, `<div class="seg pace-view-switch" style="flex:1;padding:3px">${[['day','Day'],['week','Week'],['month','Month'],['year','Year'],['allyears','All years']].map(([view,label]) => `<button class="${S.view === view ? 'on' : ''}" style="font-size:11px;min-height:38px" data-pace-view="${view}">${label}</button>`).join('')}</div>`);
  return html;
};
viewBody = paceCalendarBody;

let paceDragState = null, paceTouchTimer = null, paceTouchStart = null, paceSuppressClickUntil = 0;
function paceClearDragStyles() {
  document.querySelectorAll('.pace-task-row.is-dragging,.pace-drop-target').forEach(element => element.classList.remove('is-dragging','pace-drop-target'));
}
function paceTargetAt(x, y) {
  const element = document.elementFromPoint(x, y);
  return element && element.closest ? element.closest('[data-pace-date],.pace-task-row') : null;
}
function pacePayloadFromRow(row) {
  return { taskId: row.dataset.paceTask, instanceId: row.dataset.paceInstance, date: row.dataset.paceFrom };
}
function paceBindInteractions() {
  if (document.documentElement.dataset.paceCalendarBound) return;
  document.documentElement.dataset.paceCalendarBound = '1';
  document.addEventListener('click', event => {
    if (Date.now() < paceSuppressClickUntil) { event.preventDefault(); event.stopPropagation(); return; }
    const view = event.target.closest('[data-pace-view]');
    if (view) { paceSetView(view.dataset.paceView); return; }
    const year = event.target.closest('[data-pace-year]');
    if (year) { paceChooseYear(Number(year.dataset.paceYear)); return; }
    const categoryPick = event.target.closest('[data-pick-category]');
    if (categoryPick) { paceApplyCategory(categoryPick.dataset.pickTask, categoryPick.dataset.pickCategory, categoryPick.dataset.pickDate); return; }
    const categoryFilter = event.target.closest('[data-category-filter]');
    if (categoryFilter) { S.calCategoryFilter = categoryFilter.dataset.categoryFilter; save(); render(); return; }
    const repeatFilter = event.target.closest('[data-repeat-filter]');
    if (repeatFilter) { S.calRepeatFilter = repeatFilter.dataset.repeatFilter; save(); render(); return; }
    const dateCell = event.target.closest('[data-pace-date]');
    if (dateCell) { calSelectDay(dateCell.dataset.paceDate); return; }
    const month = event.target.closest('[data-month][data-year]');
    if (month) { const date = new Date(Number(month.dataset.year), Number(month.dataset.month), 1); S.sel = calDateKey(date); S.view = 'month'; save(); render(); return; }
    const taskRow = event.target.closest('.pace-task-row');
    if (taskRow && !event.target.closest('.pace-drag-handle')) paceRebuildTaskSheet(taskRow.dataset.paceTask, taskRow.dataset.paceFrom);
  });
  document.addEventListener('dragstart', event => {
    const row = event.target.closest && event.target.closest('.pace-task-row');
    if (!row) return;
    paceDragState = pacePayloadFromRow(row); row.classList.add('is-dragging');
    event.dataTransfer.effectAllowed = 'move';
    event.dataTransfer.setData('text/plain', JSON.stringify(paceDragState));
  });
  document.addEventListener('dragover', event => {
    const target = event.target.closest && event.target.closest('[data-pace-date],.pace-task-row');
    if (!target) return;
    event.preventDefault();
    document.querySelectorAll('.pace-drop-target').forEach(element => element.classList.remove('pace-drop-target'));
    target.classList.add('pace-drop-target');
  });
  document.addEventListener('drop', event => {
    const target = event.target.closest && event.target.closest('[data-pace-date],.pace-task-row');
    if (!target) return;
    event.preventDefault();
    let payload = paceDragState;
    try { payload = JSON.parse(event.dataTransfer.getData('text/plain')) || payload; } catch (_) {}
    if (!payload) return;
    if (target.classList.contains('pace-task-row')) {
      const after = event.clientY > target.getBoundingClientRect().top + target.getBoundingClientRect().height / 2;
      paceApplyDrop(payload, target.dataset.paceFrom, target.dataset.paceInstance, after);
    } else paceApplyDrop(payload, target.dataset.paceDate, null, false);
    paceDragState = null; paceClearDragStyles();
  });
  document.addEventListener('dragend', () => { paceDragState = null; paceClearDragStyles(); });
  document.addEventListener('pointerdown', event => {
    const handle = event.target.closest && event.target.closest('.pace-drag-handle');
    if (!handle || (event.pointerType !== 'touch' && event.pointerType !== 'pen')) return;
    const row = handle.closest('.pace-task-row');
    if (!row) return;
    paceTouchStart = { x: event.clientX, y: event.clientY, row, pointerId: event.pointerId, payload: pacePayloadFromRow(row) };
    clearTimeout(paceTouchTimer);
    paceTouchTimer = setTimeout(() => {
      if (!paceTouchStart) return;
      paceDragState = paceTouchStart.payload;
      row.classList.add('is-dragging');
      try { handle.setPointerCapture(paceTouchStart.pointerId); } catch (_) {}
      if (navigator.vibrate) navigator.vibrate(12);
    }, 400);
  });
  document.addEventListener('pointermove', event => {
    if (!paceTouchStart || event.pointerId !== paceTouchStart.pointerId) return;
    if (!paceDragState) {
      if (Math.abs(event.clientX - paceTouchStart.x) > 10 || Math.abs(event.clientY - paceTouchStart.y) > 10) { clearTimeout(paceTouchTimer); paceTouchStart = null; }
      return;
    }
    event.preventDefault();
    const target = paceTargetAt(event.clientX, event.clientY);
    document.querySelectorAll('.pace-drop-target').forEach(element => element.classList.remove('pace-drop-target'));
    if (target) target.classList.add('pace-drop-target');
  }, { passive: false });
  document.addEventListener('pointerup', event => {
    if (!paceTouchStart || event.pointerId !== paceTouchStart.pointerId) return;
    clearTimeout(paceTouchTimer);
    if (paceDragState) {
      const target = paceTargetAt(event.clientX, event.clientY);
      if (target && target.classList.contains('pace-task-row')) {
        const rect = target.getBoundingClientRect();
        paceApplyDrop(paceDragState, target.dataset.paceFrom, target.dataset.paceInstance, event.clientY > rect.top + rect.height / 2);
      } else if (target) paceApplyDrop(paceDragState, target.dataset.paceDate || target.dataset.date, null, false);
      paceSuppressClickUntil = Date.now() + 400;
    }
    paceDragState = null; paceTouchStart = null; paceClearDragStyles();
  });
  document.addEventListener('pointercancel', () => { clearTimeout(paceTouchTimer); paceTouchStart = null; paceDragState = null; paceClearDragStyles(); });
}
paceBindInteractions();
