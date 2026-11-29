// Web add-task sheet, repeat rules, and reminders.
var PACE_ADD_CATEGORIES = [
  { id: 'health', name: 'Health', color: '#E86F6F', words: ['doctor', 'dentist', 'medicine', 'tablet', 'gym', 'walk', 'run', 'yoga', 'therapist', 'physio', 'appointment'] },
  { id: 'family', name: 'Family', color: '#F2A04B', words: ['mum', 'mom', 'dad', 'kids', 'family', 'birthday', 'school', 'pick up', 'pickup', 'visit', 'friend'] },
  { id: 'work', name: 'Work', color: '#5B6BD5', words: ['work', 'meeting', 'email', 'report', 'client', 'boss', 'presentation', 'spreadsheet', 'project'] },
  { id: 'home', name: 'Home', color: '#35704E', words: ['clean', 'tidy', 'wash', 'laundry', 'kitchen', 'bedroom', 'bins', 'garden', 'cook', 'dishes', 'vacuum', 'mop'] },
  { id: 'money', name: 'Money', color: '#C9920E', words: ['bill', 'pay', 'budget', 'bank', 'invoice', 'tax', 'electricity'] },
  { id: 'errands', name: 'Errands', color: '#20A39E', words: ['shop', 'groceries', 'buy', 'post office', 'pharmacy', 'petrol', 'fuel', 'drop off', 'collect', 'parcel'] },
  { id: 'rest', name: 'Rest', color: '#8E7CC3', words: ['rest', 'nap', 'read', 'bath', 'breathe', 'meditate', 'break', 'sit outside'] },
  { id: 'other', name: 'Other', color: '#7A8699', words: [] }
];
var PACE_ADD_STATE = null;
var PACE_ADD_DAYS = [['M', 1], ['T', 2], ['W', 3], ['T', 4], ['F', 5], ['S', 6], ['S', 7]];

function paceAddRemoveReminderSwitches(html) {
  var marker = '<div class="card mt2"><b>More reminders</b>', start = html.indexOf(marker);
  if (start < 0) return html;
  var tags = /<\/?div\b[^>]*>/gi, depth = 0, match;
  tags.lastIndex = start;
  while ((match = tags.exec(html))) {
    if (/^<\/div/i.test(match[0])) depth--;
    else depth++;
    if (depth === 0) return html.slice(0, start) + html.slice(tags.lastIndex);
  }
  return html;
}
(function paceAddFilterSettingsSwitches() {
  if (typeof SC === 'undefined' || typeof SC.settings !== 'function') return;
  var original = SC.settings;
  SC.settings = function () { return paceAddRemoveReminderSwitches(original()); };
})();

function paceAddEscape(value) {
  return String(value == null ? '' : value).replace(/[&<>"']/g, function (c) {
    return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
  });
}
function paceAddCategory(id) {
  return PACE_ADD_CATEGORIES.find(function (item) { return item.id === id; }) || PACE_ADD_CATEGORIES[7];
}
function paceAddGuessCategory(title) {
  var text = ' ' + String(title || '').toLowerCase() + ' ';
  for (var i = 0; i < PACE_ADD_CATEGORIES.length - 1; i++) {
    if (PACE_ADD_CATEGORIES[i].words.some(function (word) { return text.indexOf(word) >= 0; })) return PACE_ADD_CATEGORIES[i].id;
  }
  return 'other';
}
function paceAddDateHasText(text) {
  return /\b(today|tomorrow|day after tomorrow|in \d+ days?|next (?:mon|tue|wed|thu|fri|sat|sun)\w*|(?:mon|tue|wed|thu|fri|sat|sun)\w*)\b|\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}\/\d{1,2}(?:\/\d{2,4})?\b|\b\d{1,2} (?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)\w*\b/i.test(text);
}
function paceAddTimeHasText(text) {
  return /\b(?:at\s*)?\d{1,2}(?::[0-5]\d)?\s*(?:am|pm)\b|\b\d{1,2}:[0-5]\d\b|\b(?:noon|in the morning|in the afternoon|in the evening)\b/i.test(text);
}
function paceAddDurationHasText(text) {
  return /\bfor\s+\d+(?:\.\d+)?\s*(?:hours?|hrs?|minutes?|mins?)\b/i.test(text);
}
function paceAddParse(text, baseDate) {
  var parsed = null, source = String(text || '');
  var normalized = source.replace(/\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b/i, function (match, hour, minute, suffix, offset, whole) {
    return /\bat\s*$/.test(whole.slice(0, offset)) ? match : 'at ' + match;
  });
  try {
    if (window.CalmLogic && typeof window.CalmLogic.parseItem === 'function') parsed = window.CalmLogic.parseItem(normalized, baseDate);
  } catch (error) { parsed = null; }
  if (parsed) return {
    title: parsed.title || String(text || '').trim(), date: parsed.date || baseDate,
    time: parsed.time || '', minutes: Number(parsed.durationMin) || 15
  };
  if (typeof parseSentence === 'function') {
    var old = parseSentence(text);
    return { title: old.t, date: old.day || baseDate, time: old.at ? String(Math.floor(old.at / 60)).padStart(2, '0') + ':' + String(old.at % 60).padStart(2, '0') : '', minutes: old.m || 15 };
  }
  return { title: String(text || '').trim(), date: baseDate, time: '', minutes: 15 };
}
function paceAddInitialDate() {
  return typeof S.sel === 'string' && calDateFromKey(S.sel) ? S.sel : calTodayKey();
}
function paceAddSizes(minutes) {
  var m = Math.max(1, Number(minutes) || 15);
  return { bad: Math.max(3, Math.round(m / 4)), ok: m, great: Math.max(m, Math.round(m * 1.6 / 5) * 5) };
}
function paceAddSheet() {
  var base = paceAddInitialDate();
  PACE_ADD_STATE = {
    text: '', title: '', date: base, baseDate: base, time: '', minutes: 15,
    category: 'other', categoryTouched: false,
    dateTouched: false, timeTouched: false, durationTouched: false,
    durationPreset: '15', repeatMode: 'daily',
    custom: { every: 1, unit: 'days', weekdays: [], weekdaysTouched: false, end: 'never', until: calKeyOffset(30, base), count: 10 },
    remind: true, leaveBy: true
  };
  paceAddRender();
}
function paceAddRender() {
  if (!PACE_ADD_STATE) return;
  var oldSheet = document.querySelector('#phone > .sheetbg > .sheet'), scrollTop = oldSheet ? oldSheet.scrollTop : 0;
  closeSheets();
  var w = PACE_ADD_STATE, category = paceAddCategory(w.category), sizes = paceAddSizes(w.minutes);
  var repeatOptions = [['daily', 'Daily'], ['weekdays', 'Weekdays'], ['weekly', 'Weekly'], ['monthly', 'Monthly'], ['never', 'Never'], ['custom', 'Custom…']];
  var categoryPills = PACE_ADD_CATEGORIES.map(function (item) {
    var selected = w.category === item.id;
    return `<button type="button" class="pace-add-chip pace-add-cat ${selected ? 'on' : ''}" data-pace-cat="${item.id}" style="--pace-cat:${item.color}" onclick="paceAddChooseCategory('${item.id}')">${item.name}</button>`;
  }).join('');
  var repeatPills = repeatOptions.map(function (item) {
    return `<button type="button" class="pace-add-chip ${w.repeatMode === item[0] ? 'on' : ''}" onclick="paceAddChooseRepeat('${item[0]}')">${item[1]}</button>`;
  }).join('');
  var custom = w.repeatMode === 'custom' ? `<div class="pace-add-custom">
    <div class="pace-add-custom-line"><b>Custom: every</b><input aria-label="Repeat interval" type="number" min="1" max="99" value="${w.custom.every}" onchange="paceAddCustomValue('every',this.value)"><div class="pace-add-pills">${[['days','days'],['weeks','weeks'],['months','months']].map(function (item) { return `<button type="button" class="pace-add-chip ${w.custom.unit === item[0] ? 'on' : ''}" onclick="paceAddCustomValue('unit','${item[0]}')">${item[1]}</button>`; }).join('')}</div></div>
    ${w.custom.unit === 'weeks' ? `<div class="pace-add-pills pace-add-weekdays" aria-label="Repeat weekdays">${PACE_ADD_DAYS.map(function (day) { return `<button type="button" class="pace-add-chip ${w.custom.weekdays.indexOf(day[1]) >= 0 ? 'on' : ''}" aria-pressed="${w.custom.weekdays.indexOf(day[1]) >= 0}" onclick="paceAddToggleWeekday(${day[1]})">${day[0]}</button>`; }).join('')}</div>` : ''}
    <div class="pace-add-end"><b>Ends</b><div class="pace-add-pills">${[['never','Never'],['date','On a date'],['count','After N times']].map(function (item) { return `<button type="button" class="pace-add-chip ${w.custom.end === item[0] ? 'on' : ''}" onclick="paceAddCustomValue('end','${item[0]}')">${item[1]}</button>`; }).join('')}</div></div>
    ${w.custom.end === 'date' ? `<input class="pace-add-end-input" aria-label="Repeat ends on" type="date" value="${paceAddEscape(w.custom.until)}" onchange="paceAddCustomValue('until',this.value)">` : ''}
    ${w.custom.end === 'count' ? `<label class="pace-add-count">Times<input aria-label="Number of repeats" type="number" min="1" max="999" value="${w.custom.count}" onchange="paceAddCustomValue('count',this.value)"></label>` : ''}
  </div>` : '';
  var reminderInfo = typeof Notification === 'undefined' ? 'In-page reminders work while Pace is open.' : Notification.permission === 'denied' ? 'Browser alerts are blocked. In-page reminders still work.' : '5 min before, always on';
  var html = `<div class="pace-add-head"><h2>New task</h2><button type="button" class="pace-add-cancel" onclick="closeSheets()">Cancel</button></div>
  <div class="pace-add-sheet">
    <label class="pace-add-label" for="paceAddSentence">One sentence</label>
    <input id="paceAddSentence" class="pace-add-sentence" type="text" autocomplete="off" placeholder="Pick up parcel tomorrow 4pm for 15 min" value="${paceAddEscape(w.text)}" oninput="paceAddText(this.value)">
    <div class="pace-add-read" id="paceAddRead">Pace read: <b>${paceAddEscape(calDateLabel(w.date, true))} · ${paceAddEscape(w.time ? paceAddTimeLabel(w.time) : 'Any time')} · ${w.minutes} min</b></div>
    <div class="pace-add-row"><b class="pace-add-row-title">Category</b><div class="pace-add-categories">${categoryPills}</div></div>
    <div class="pace-add-row"><b class="pace-add-row-title">When</b><div class="pace-add-fields"><label><span>Date</span><input id="paceAddDate" type="date" value="${paceAddEscape(w.date)}" onchange="paceAddChange('date',this.value)"></label><label><span>Time</span><input id="paceAddTime" type="time" value="${paceAddEscape(w.time)}" onchange="paceAddChange('time',this.value)"></label></div></div>
    <div class="pace-add-row pace-add-stack"><b class="pace-add-row-title">How long</b><div class="pace-add-pills pace-add-durations">${[5, 15, 30, 60].map(function (m) { return `<button type="button" class="pace-add-chip ${String(w.minutes) === String(m) ? 'on' : ''}" data-pace-duration="${m}" onclick="paceAddSetDuration(${m})">${m}</button>`; }).join('')}<button type="button" class="pace-add-chip ${w.durationPreset === 'custom' ? 'on' : ''}" data-pace-duration="custom" onclick="paceAddSetDuration('custom')">Custom</button></div><label id="paceAddCustomWrap" class="pace-add-custom-duration" ${w.durationPreset === 'custom' ? '' : 'hidden'}><span>Minutes</span><input id="paceAddCustomMinutes" type="number" min="1" max="1440" value="${w.minutes}" onchange="paceAddChange('minutes',this.value)"></label></div>
    <div class="pace-add-row pace-add-stack"><b class="pace-add-row-title">Repeat</b><div class="pace-add-pills pace-add-repeat">${repeatPills}</div>${custom}</div>
    <div class="pace-add-row"><div><b>Reminder</b><small>${paceAddEscape(reminderInfo)}</small></div><button type="button" role="switch" aria-checked="${w.remind}" class="pace-add-switch ${w.remind ? 'on' : ''}" onclick="paceAddToggle('remind')" aria-label="Task reminder"></button></div>
    <div class="pace-add-row"><div><b>Leave-by alert</b><small>Travel ${Number(S.travel) || 10} min</small></div><button type="button" role="switch" aria-checked="${w.leaveBy}" class="pace-add-switch ${w.leaveBy ? 'on' : ''}" onclick="paceAddToggle('leaveBy')" aria-label="Leave-by alert"></button></div>
    <div class="pace-add-row pace-add-stack"><b class="pace-add-row-title">Day size</b><div class="pace-add-pills pace-add-sizes"><span class="pace-add-chip ${S.mood === 'bad' ? 'on' : ''}" id="paceAddBad">Bad: ${sizes.bad} min</span><span class="pace-add-chip ${S.mood === 'ok' ? 'on' : ''}" id="paceAddOk">Ok: ${sizes.ok} min</span><span class="pace-add-chip ${S.mood === 'great' ? 'on' : ''}" id="paceAddGreat">Great: ${sizes.great} min</span></div></div>
  </div><div class="pace-add-footer"><button type="button" class="btn" onclick="paceAddSave()">Add to my day</button></div>`;
  paceAddEnsureStyle();
  sheet(html);
  var newSheet = document.querySelector('#phone > .sheetbg > .sheet');
  if (newSheet) newSheet.scrollTop = scrollTop;
}
function paceAddTimeLabel(value) {
  var m = /^(\d{2}):(\d{2})$/.exec(String(value || ''));
  if (!m) return value;
  var h = +m[1], suffix = h >= 12 ? 'pm' : 'am';
  return (h % 12 || 12) + ':' + m[2] + ' ' + suffix;
}
function paceAddText(value) {
  var w = PACE_ADD_STATE;
  if (!w) return;
  w.text = value;
  var parsed = paceAddParse(value, w.baseDate), text = String(value || '');
  w.title = parsed.title;
  if (!w.dateTouched) w.date = paceAddDateHasText(text) ? parsed.date : w.baseDate;
  if (w.custom.unit === 'weeks' && !w.custom.weekdaysTouched) w.custom.weekdays = [((calDateFromKey(w.date).getDay() + 6) % 7) + 1];
  if (!w.timeTouched) w.time = paceAddTimeHasText(text) ? parsed.time : '';
  if (!w.durationTouched) {
    w.minutes = paceAddDurationHasText(text) ? parsed.minutes : 15;
    w.durationPreset = [5, 15, 30, 60].indexOf(w.minutes) >= 0 ? String(w.minutes) : 'custom';
  }
  if (!w.categoryTouched) w.category = paceAddGuessCategory(parsed.title);
  paceAddRefreshLive();
}
function paceAddRefreshLive() {
  var w = PACE_ADD_STATE;
  if (!w) return;
  var date = document.getElementById('paceAddDate'), time = document.getElementById('paceAddTime');
  if (date) date.value = w.date;
  if (time) time.value = w.time;
  var read = document.getElementById('paceAddRead');
  if (read) read.innerHTML = 'Pace read: <b>' + paceAddEscape(calDateLabel(w.date, true)) + ' · ' + paceAddEscape(w.time ? paceAddTimeLabel(w.time) : 'Any time') + ' · ' + w.minutes + ' min</b>';
  document.querySelectorAll('[data-pace-cat]').forEach(function (button) { button.classList.toggle('on', button.getAttribute('data-pace-cat') === w.category); });
  document.querySelectorAll('[data-pace-duration]').forEach(function (button) {
    var key = button.getAttribute('data-pace-duration');
    button.classList.toggle('on', key === w.durationPreset || (key === 'custom' && w.durationPreset === 'custom'));
  });
  var customWrap = document.getElementById('paceAddCustomWrap'), customInput = document.getElementById('paceAddCustomMinutes');
  if (customWrap) customWrap.hidden = w.durationPreset !== 'custom';
  if (customInput) customInput.value = w.minutes;
  var sizes = paceAddSizes(w.minutes);
  [['paceAddBad', 'Bad: ' + sizes.bad + ' min'], ['paceAddOk', 'Ok: ' + sizes.ok + ' min'], ['paceAddGreat', 'Great: ' + sizes.great + ' min']].forEach(function (item) {
    var el = document.getElementById(item[0]); if (el) el.textContent = item[1];
  });
}
function paceAddChange(key, value) {
  var w = PACE_ADD_STATE;
  if (!w) return;
  if (key === 'date') {
    w.date = value || calTodayKey(); w.dateTouched = true;
    if (w.custom.unit === 'weeks' && !w.custom.weekdaysTouched) w.custom.weekdays = [((calDateFromKey(w.date).getDay() + 6) % 7) + 1];
  }
  if (key === 'time') { w.time = value || ''; w.timeTouched = true; }
  if (key === 'minutes') { w.minutes = Math.max(1, Math.min(1440, Number(value) || 15)); w.durationPreset = [5, 15, 30, 60].indexOf(w.minutes) >= 0 ? String(w.minutes) : 'custom'; w.durationTouched = true; }
  if (w.custom.unit === 'weeks' && !w.custom.weekdays.length) w.custom.weekdays = [((calDateFromKey(w.date).getDay() + 6) % 7) + 1];
  paceAddRender();
}
function paceAddChooseCategory(id) {
  PACE_ADD_STATE.category = id;
  PACE_ADD_STATE.categoryTouched = true;
  paceAddRender();
}
function paceAddChooseRepeat(mode) {
  var w = PACE_ADD_STATE;
  w.repeatMode = mode;
  if (mode === 'custom' && w.custom.unit === 'weeks' && !w.custom.weekdays.length) w.custom.weekdays = [((calDateFromKey(w.date).getDay() + 6) % 7) + 1];
  paceAddRender();
}
function paceAddSetDuration(value) {
  var w = PACE_ADD_STATE;
  if (value === 'custom') w.durationPreset = 'custom';
  else { w.minutes = Number(value); w.durationPreset = String(value); w.durationTouched = true; }
  paceAddRender();
}
function paceAddToggle(key) {
  var w = PACE_ADD_STATE;
  if (key === 'remind') { w.remind = !w.remind; if (w.remind) paceAddAskPermission(); }
  if (key === 'leaveBy') w.leaveBy = !w.leaveBy;
  paceAddRender();
}
function paceAddCustomValue(key, value) {
  var w = PACE_ADD_STATE;
  if (key === 'unit') {
    w.custom.unit = value;
    if (value === 'weeks' && !w.custom.weekdays.length) w.custom.weekdays = [((calDateFromKey(w.date).getDay() + 6) % 7) + 1];
  } else if (key === 'every') w.custom.every = Math.max(1, Math.min(99, Number(value) || 1));
  else if (key === 'end') w.custom.end = value;
  else if (key === 'until') w.custom.until = value || calKeyOffset(30, w.date);
  else if (key === 'count') w.custom.count = Math.max(1, Math.min(999, Number(value) || 1));
  paceAddRender();
}
function paceAddToggleWeekday(day) {
  var days = PACE_ADD_STATE.custom.weekdays, index = days.indexOf(day);
  if (index >= 0 && days.length === 1) { toast('Choose at least one day'); return; }
  PACE_ADD_STATE.custom.weekdaysTouched = true;
  if (index >= 0) days.splice(index, 1); else days.push(day);
  days.sort(function (a, b) { return a - b; });
  paceAddRender();
}
function paceAddRepeatRule() {
  var w = PACE_ADD_STATE;
  if (w.repeatMode === 'daily') return 'every day';
  if (w.repeatMode === 'weekdays') return 'every weekday';
  if (w.repeatMode === 'weekly') return 'every week';
  if (w.repeatMode === 'monthly') return 'every month';
  if (w.repeatMode !== 'custom') return null;
  var c = w.custom, rule = 'every ' + Math.max(1, Number(c.every) || 1) + ' ' + c.unit;
  if (c.unit === 'weeks' && c.weekdays.length) rule += ';days:' + c.weekdays.join(',');
  if (c.end === 'date' && c.until) rule += ';until=' + c.until;
  if (c.end === 'count') rule += ';count=' + Math.max(1, Number(c.count) || 1);
  return rule;
}
function paceAddSave() {
  var w = PACE_ADD_STATE;
  if (!w) return;
  var parsed = paceAddParse(w.text, w.date), title = String(w.title || parsed.title || w.text || '').trim();
  if (!title) { toast('Name your task first'); return; }
  var category = paceAddCategory(w.category), minutes = Math.max(1, Number(w.minutes) || 15);
  var timeParts = String(w.time || '').split(':'), at = w.time ? (+timeParts[0] * 60 + +timeParts[1]) : 0;
  var date = w.date || calTodayKey();
  S.tasks.push({
    id: 'q' + Date.now(), t: title, ic: 'flag', at: at, m: minutes,
    s: paceAddSizes(minutes).bad, tier: 1, fixed: w.time ? 1 : 0,
    c: category.color, category: category.id, day: date,
    repeat: paceAddRepeatRule(), remind: w.remind ? [5] : [], essential: !!w.leaveBy,
    small: 'Just start it'
  });
  paceAddAskPermission();
  S.sel = date;
  S.view = 'day';
  save();
  PACE_ADD_STATE = null;
  closeSheets();
  render();
  toast(date === calTodayKey() ? 'Added to today' : 'Added for ' + calDateLabel(date, false));
}
function paceAddEnsureStyle() {
  if (document.getElementById('paceAddStyles')) return;
  var style = document.createElement('style');
  style.id = 'paceAddStyles';
  style.textContent = `
    .sheet .pace-add-head{display:flex;align-items:center;justify-content:space-between;margin:0 0 10px}
    .sheet .pace-add-head h2{font-size:21px;margin:0}
    .sheet .pace-add-cancel{background:transparent;border:0;color:var(--ink3);font:700 14px var(--fu);padding:8px}
    .sheet .pace-add-sheet{overflow:visible}
    .sheet .pace-add-label{display:block;font-size:11px;font-weight:800;color:var(--ink3);margin:0 4px 5px}
    .sheet input.pace-add-sentence{width:100%;background:var(--card);border:1px solid var(--hair);border-radius:15px;padding:13px 14px;font:700 15px var(--fu);color:var(--ink);box-shadow:none}
    .sheet .pace-add-read{font-size:11.5px;color:var(--ink3);margin:7px 4px 10px}
    .sheet .pace-add-read b{color:var(--ink);font-weight:800}
    .sheet .pace-add-row{display:flex;align-items:center;justify-content:space-between;gap:10px;background:var(--card);border-radius:15px;padding:10px 12px;margin-top:8px;min-width:0}
    .sheet .pace-add-row-title{font-size:13px;white-space:nowrap}
    .sheet .pace-add-stack{display:block}
    .sheet .pace-add-stack>.pace-add-row-title{display:block;margin-bottom:7px}
    .sheet .pace-add-categories,.sheet .pace-add-pills{display:flex;align-items:center;gap:5px;flex-wrap:wrap;min-width:0}
    .sheet .pace-add-categories{flex-wrap:nowrap;overflow-x:auto;padding:1px 0 3px;scrollbar-width:none}
    .sheet .pace-add-categories::-webkit-scrollbar{display:none}
    .sheet .pace-add-chip{border:0;border-radius:99px;background:var(--bg2);color:var(--ink);padding:6px 9px;min-height:30px;font:800 11px var(--fu);white-space:nowrap;cursor:pointer}
    .sheet .pace-add-chip.on{background:var(--accent);color:#fff}
    .sheet .pace-add-cat{background:color-mix(in srgb,var(--pace-cat) 19%,white);color:var(--ink);box-shadow:inset 0 0 0 1px color-mix(in srgb,var(--pace-cat) 50%,transparent)}
    .sheet .pace-add-cat.on{background:var(--pace-cat);color:#fff;box-shadow:none}
    .sheet .pace-add-fields{display:flex;gap:7px}
    .sheet .pace-add-fields label,.sheet .pace-add-custom-duration{display:grid;gap:2px;color:var(--ink3);font-size:9px;font-weight:800}
    .sheet .pace-add-fields input,.sheet .pace-add-custom input,.sheet .pace-add-custom-duration input{width:116px;max-width:34vw;border:0;border-radius:10px;background:var(--bg2);padding:7px 8px;color:var(--ink);font:700 11px var(--fu)}
    .sheet .pace-add-custom{background:var(--bg);border-radius:12px;padding:9px;margin-top:8px}
    .sheet .pace-add-custom-line{display:flex;align-items:center;gap:5px;flex-wrap:wrap;font-size:11px}
    .sheet .pace-add-custom-line input{width:48px;text-align:center}
    .sheet .pace-add-weekdays{margin-top:8px}
    .sheet .pace-add-weekdays .pace-add-chip{width:31px;padding:5px 0}
    .sheet .pace-add-end{display:grid;gap:6px;margin-top:9px;font-size:11px}
    .sheet .pace-add-end-input{margin-top:7px;width:100%;border:0;border-radius:10px;background:#fff;padding:8px;color:var(--ink)}
    .sheet .pace-add-count{display:flex;align-items:center;gap:8px;margin-top:8px;font-size:11px}
    .sheet .pace-add-count input{width:68px}
    .sheet .pace-add-row small{display:block;color:var(--ink3);font-size:10.5px;margin-top:2px}
    .sheet .pace-add-switch{width:40px;height:24px;flex:none;border:0;border-radius:99px;background:#c6ccda;position:relative;padding:0}
    .sheet .pace-add-switch:after{content:'';position:absolute;left:3px;top:3px;width:18px;height:18px;border-radius:50%;background:#fff;transition:transform .15s}
    .sheet .pace-add-switch.on{background:#35704e}
    .sheet .pace-add-switch.on:after{transform:translateX(16px)}
    .sheet .pace-add-sizes{gap:5px}
    .sheet .pace-add-sizes .pace-add-chip{padding:6px 8px;font-size:10px;cursor:default}
    .sheet .pace-add-footer{position:sticky;bottom:-30px;background:var(--bg);padding:8px 0 4px;margin-top:8px}
    .sheet .pace-add-footer .btn{width:100%;margin:0;border-radius:15px}
    .sheet .pace-add-custom-duration{margin-top:7px;display:flex;align-items:center;gap:8px}
    .sheet .pace-add-custom-duration[hidden]{display:none}
    @media(max-width:390px){.sheet .pace-add-row{padding:9px}.sheet .pace-add-fields input{width:104px}.sheet .pace-add-chip{padding-left:7px;padding-right:7px}}
  `;
  document.head.appendChild(style);
}
function paceAddAskPermission() {
  if (!('Notification' in window) || Notification.permission !== 'default') return;
  try {
    var result = Notification.requestPermission();
    if (result && typeof result.then === 'function') result.then(function () {
      var hint = document.querySelector('.pace-add-row small');
      if (hint && Notification.permission === 'denied') hint.textContent = 'Browser alerts are blocked. In-page reminders still work.';
    });
  } catch (error) { /* In-page reminders remain available. */ }
}
function paceAddFirstUsePermission() {
  var key = 'pace-notification-requested';
  try {
    if (localStorage.getItem(key) || !('Notification' in window)) return;
    localStorage.setItem(key, '1');
  } catch (error) { /* Permission can still be requested from the task sheet. */ }
  paceAddAskPermission();
}
function paceAddReminderKey(task, date, fireAt) {
  return 'pace-reminder-fired:' + date + ':' + String(task.id) + ':' + fireAt;
}
function paceAddReminderTick() {
  if (typeof document === 'undefined' || typeof S === 'undefined' || !Array.isArray(S.tasks) || S.scr === 'door') return;
  var now = new Date(), today = calTodayKey(), planned = {};
  try { plan().items.forEach(function (item) { planned[String(item.id)] = item; }); } catch (error) { planned = {}; }
  S.tasks.forEach(function (task) {
    var reminders = Array.isArray(task.remind) ? task.remind : [];
    if (!reminders.length || S.done && S.done[task.id]) return;
    var taskDate = task.day || task._nativeDate || today;
    var date = taskDate > today ? taskDate : (task.repeat ? today : taskDate);
    if (date < today) return;
    var startMinute = Number(task.at) || (planned[String(task.id)] && Number(planned[String(task.id)].start)) || 0;
    if (!startMinute) return;
    var start = new Date(date + 'T00:00:00');
    start.setMinutes(startMinute);
    if (now >= start) return;
    var before = Math.max(0, Number(reminders[0]) || 5), fire = new Date(start.getTime() - before * 60000);
    if (now < fire) return;
    var key = paceAddReminderKey(task, date, fire.getTime());
    try { if (localStorage.getItem(key)) return; localStorage.setItem(key, '1'); } catch (error) {}
    var title = String(task.t || task.title || 'Your task');
    if (document.hidden && 'Notification' in window && Notification.permission === 'granted') {
      try { new Notification('Coming up in ' + before + ' min', { body: title, tag: key }); } catch (error) { toast('Reminder: ' + title); }
    } else toast('Reminder in ' + before + ' min: ' + title);
  });
}
(function paceAddInstallReminders() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return;
  document.addEventListener('pointerdown', paceAddFirstUsePermission, { once: true, capture: true });
  document.addEventListener('keydown', paceAddFirstUsePermission, { once: true, capture: true });
  window.addEventListener('focus', paceAddReminderTick);
  document.addEventListener('visibilitychange', function () { if (!document.hidden) paceAddReminderTick(); });
  setInterval(paceAddReminderTick, 15000);
})();
