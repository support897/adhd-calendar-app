/* Pace web/native state bridge. Loaded after the mockup's k.js layer. */
(function (host, make) {
  var api = make();
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  if (host) host.PaceData = api;
  if (host && host.document && host.PaceFB) {
    api.attach(host.PaceFB, {
      get: function () { return S; },
      set: function (next) { S = next; },
      render: function () { render(); },
    });
  }
})(typeof window !== "undefined" ? window : (typeof globalThis !== "undefined" ? globalThis : this), function () {
  "use strict";

  var WEEK = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  var MONTH = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  var COLORS = ["#5b6bd5", "#8cc5b0", "#35704e", "#6b5bb0", "#8b99e4", "#21392e"];
  var CATEGORY_COLORS = { health: "#E86F6F", family: "#F2A04B", work: "#5B6BD5", home: "#35704E", money: "#C9920E", errands: "#20A39E", rest: "#8E7CC3", other: "#7A8699", general: "#7A8699" };
  var SEEN_KEY = "pace-sync-seen-v1";

  function clone(x) {
    if (x === undefined) return undefined;
    return JSON.parse(JSON.stringify(x));
  }
  function obj(x) { return x && typeof x === "object" && !Array.isArray(x) ? x : {}; }
  function arr(x) { return Array.isArray(x) ? x : []; }
  function categoryColor(category) { return CATEGORY_COLORS[String(category || "").toLowerCase()] || null; }
  function equal(a, b) { return JSON.stringify(a) === JSON.stringify(b); }
  function localKey(date) {
    var d = date || new Date();
    return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
  }
  function keyDate(key) {
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(key || ""));
    return m ? new Date(+m[1], +m[2] - 1, +m[3], 12) : null;
  }
  function addDays(key, count) {
    var d = keyDate(key);
    if (!d) return key;
    d.setDate(d.getDate() + count);
    return localKey(d);
  }
  function weekKeys(today) {
    var d = keyDate(today);
    if (!d) return [];
    var mondayOffset = (d.getDay() + 6) % 7;
    d.setDate(d.getDate() - mondayOffset);
    var monday = localKey(d);
    return Array.from({ length: 7 }, function (_, i) { return addDays(monday, i); });
  }
  function minutes(time) {
    var m = /^(\d{1,2}):(\d{2})$/.exec(String(time || ""));
    return m ? (+m[1] * 60 + +m[2]) : 0;
  }
  function clock(min) {
    if (min === null || min === undefined || +min <= 0) return null;
    var n = Math.max(0, Math.round(+min));
    return String(Math.floor(n / 60) % 24).padStart(2, "0") + ":" + String(n % 60).padStart(2, "0");
  }
  function weekDay(key) {
    var d = keyDate(key);
    return d ? d.getDay() : -1;
  }
  function repeatCore(rule, base, key) {
    var parts = rule.split(";"), head = parts.shift().trim(), every = /^every\s+(\d+)\s+(days?|weeks?|months?)$/.exec(head);
    var selected = null, wd = weekDay(key), baseWd = weekDay(base), baseDay = keyDate(base), targetDay = keyDate(key);
    var dayDiff = (Date.UTC(targetDay.getFullYear(), targetDay.getMonth(), targetDay.getDate()) - Date.UTC(baseDay.getFullYear(), baseDay.getMonth(), baseDay.getDate())) / 86400000;
    parts.forEach(function (part) {
      var m = /^days\s*:\s*([0-7](?:\s*,\s*[0-7])*)$/.exec(part.trim());
      if (m) selected = m[1].split(",").map(Number);
    });
    if (every) {
      var interval = Math.max(1, Number(every[1]) || 1), unit = every[2].replace(/s$/, "");
      if (unit === "day") return dayDiff >= 0 && dayDiff % interval === 0;
      if (unit === "week") {
        var baseDate = keyDate(base), targetDate = keyDate(key);
        var baseMonday = new Date(baseDate); baseMonday.setDate(baseMonday.getDate() - ((baseMonday.getDay() + 6) % 7));
        var targetMonday = new Date(targetDate); targetMonday.setDate(targetMonday.getDate() - ((targetMonday.getDay() + 6) % 7));
        var weekDiff = Math.round((Date.UTC(targetMonday.getFullYear(), targetMonday.getMonth(), targetMonday.getDate()) - Date.UTC(baseMonday.getFullYear(), baseMonday.getMonth(), baseMonday.getDate())) / 604800000);
        if (weekDiff < 0 || weekDiff % interval !== 0) return false;
        var value = selected ? (selected.indexOf(0) >= 0 ? wd : (wd === 0 ? 7 : wd)) : wd;
        return selected ? selected.indexOf(value) >= 0 : wd === baseWd;
      }
      if (unit === "month") {
        var a = keyDate(base), b = keyDate(key);
        var monthDiff = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth();
        if (monthDiff < 0 || monthDiff % interval !== 0) return false;
        var targetDay = Math.min(a.getDate(), new Date(b.getFullYear(), b.getMonth() + 1, 0).getDate());
        return b.getDate() === targetDay;
      }
    }
    if (head === "every day" || head === "daily") return true;
    if (head === "every weekday" || head === "weekdays") return wd >= 1 && wd <= 5;
    if (head === "every weekend" || head === "weekends") return wd === 0 || wd === 6;
    if (head === "every week" || head === "weekly") return wd === baseWd;
    if (head === "every month" || head === "monthly") {
      var baseDate = keyDate(base), targetDate = keyDate(key);
      return targetDate.getDate() === Math.min(baseDate.getDate(), new Date(targetDate.getFullYear(), targetDate.getMonth() + 1, 0).getDate());
    }
    var named = WEEK[wd];
    if (head === "every " + String(named).toLowerCase()) return true;
    var days = /^days\s*:\s*([0-7](?:\s*,\s*[0-7])*)$/.exec(head);
    if (days) {
      var picks = days[1].split(",").map(Number);
      // A zero means JavaScript weekday numbering; otherwise use ISO weekday numbering.
      var value = picks.indexOf(0) >= 0 ? wd : (wd === 0 ? 7 : wd);
      return picks.indexOf(value) >= 0;
    }
    return false;
  }
  function matchesRepeat(task, key) {
    var base = String(task.date || "");
    var rule = String(task.repeat || "").toLowerCase().trim();
    if (!rule) return key === base;
    if (!keyDate(base) || !keyDate(key) || key < base) return false;
    var parts = rule.split(";"), until = null, count = null;
    parts.slice(1).forEach(function (part) {
      var m = /^until=(\d{4}-\d{2}-\d{2})$/.exec(part.trim());
      if (m) until = m[1];
      m = /^count=(\d+)$/.exec(part.trim());
      if (m) count = Math.max(1, Number(m[1]));
    });
    if (until && key > until) return false;
    if (!repeatCore(rule, base, key)) return false;
    if (count == null) return true;
    var occurrences = 0, day = base;
    while (day <= key) {
      if (repeatCore(rule, base, day) && ++occurrences > count) return false;
      if (day === key) break;
      day = addDays(day, 1);
    }
    return occurrences > 0 && occurrences <= count;
  }
  function isDone(task, key) {
    if (task.repeat) return arr(task.doneDates).indexOf(key) >= 0 || task.status === "done";
    return task.status === "done" && (!task.doneOn || task.doneOn === key || task.date === key) || task.doneOn === key;
  }
  function taskView(task, key) {
    var t = {
      id: String(task.id), t: task.title || "", ic: task.icon || "flag",
      at: minutes(task.time), m: Number(task.durationMin) || 25,
      s: Number(task.durationMin) ? Math.max(2, Math.round(Number(task.durationMin) / 4)) : 5,
      g: 0, tier: Number(task.priority) || 1, c: task.color || categoryColor(task.category) || COLORS[0],
      small: task.minVersion || "Just start it", goal: task.goalId || undefined,
      fixed: task.time ? 1 : 0, parked: task.status === "parked" ? 1 : 0,
      category: task.category || null, essential: !!task.essential,
      repeat: task.repeat || null, remind: Array.isArray(task.remind) ? clone(task.remind) : [], instanceDate: key,
      date: task.date, _nativeDate: task.date, _nativeRepeat: task.repeat || null,
      _native: true,
    };
    if (task.fullVersion) t.full = task.fullVersion;
    if (task.allDay) t.fixed = 1;
    return t;
  }
  function stepView(task) {
    var d = keyDate(task.date);
    var done = task.status === "done" || arr(task.doneDates).indexOf(task.date) >= 0;
    return {
      id: String(task.id), _nativeTaskId: String(task.id), _date: task.date,
      d: d ? d.getDate() : 1, mo: d ? MONTH[d.getMonth()] : "",
      t: task.title || "", m: Number(task.durationMin) || 25,
      mv: task.minVersion || "Just start it", done: done ? 1 : 0,
      who: null, weekStart: task.weekStart || (task.chunk && task.chunk.weekStart) || "",
    };
  }

  function calendarRange(selected) {
    var date = keyDate(selected) || keyDate(localKey());
    var year = date.getFullYear() - 1;
    return { start: year + "-01-01", end: (year + 2) + "-12-31" };
  }
  function dayOrderFor(root, key) {
    var list = arr(obj(root.dayOrder)[key]), rank = new Map();
    list.forEach(function (id, index) { rank.set(String(id), index); });
    return rank;
  }
  function calendarData(root, selected) {
    var range = calendarRange(selected), cal = {}, calDots = {}, key = range.start;
    while (key <= range.end) { cal[key] = []; calDots[key] = []; key = addDays(key, 1); }
    arr(root.tasks).forEach(function (task) {
      if (!task || task.id == null || task.title == null || task.archived) return;
      var day = range.start;
      while (day <= range.end) {
        if (matchesRepeat(task, day) && arr(task.skipDates).indexOf(day) < 0) {
          var category = task.category || null, color = task.color || categoryColor(category) || COLORS[0];
          cal[day].push({
            id: String(task.id), taskId: String(task.id), instanceId: String(task.id) + "@" + day,
            t: task.title || "", title: task.title || "", ic: task.icon || "flag",
            at: minutes(task.time), m: Number(task.durationMin) || 25,
            c: color, color: color, category: category, repeat: task.repeat || null,
            date: day, done: isDone(task, day), fixed: !!task.time,
            skipDates: arr(task.skipDates).slice(), dayOrder: null,
            _nativeDate: task.date, _nativeRepeat: task.repeat || null, _native: true,
          });
        }
        day = addDays(day, 1);
      }
    });
    Object.keys(cal).forEach(function (dayKey) {
      var rank = dayOrderFor(root, dayKey), rows = cal[dayKey];
      rows.forEach(function (row, index) { row._stableIndex = index; });
      rows.sort(function (a, b) {
        var ai = rank.has(a.taskId), bi = rank.has(b.taskId);
        if (ai && bi && rank.get(a.taskId) !== rank.get(b.taskId)) return rank.get(a.taskId) - rank.get(b.taskId);
        if (ai !== bi) return ai ? -1 : 1;
        if (!ai && a.at && b.at && a.at !== b.at) return a.at - b.at;
        if (!ai && a.at && !b.at) return -1;
        if (!ai && !a.at && b.at) return 1;
        return a._stableIndex - b._stableIndex;
      });
      rows.forEach(function (row, index) { row.dayOrder = index; delete row._stableIndex; });
      calDots[dayKey] = Array.from(new Set(rows.map(function (row) { return row.c; }).filter(Boolean))).slice(0, 4);
    });
    return { cal: cal, calDots: calDots };
  }
  function toS(root, todayKey, prevS) {
    root = obj(root);
    var today = todayKey || localKey();
    var settings = obj(root.settings), appearance = obj(settings.appearance), rawNotif = obj(settings.notif);
    var previous = prevS || {};
    var tasksRoot = arr(root.tasks);
    var tasks = tasksRoot.filter(function (task) {
      return task && task.id != null && task.title != null && !task.archived && matchesRepeat(task, today) && arr(task.skipDates).indexOf(today) < 0;
    }).map(function (task) { return taskView(task, today); });
    var todayOrder = dayOrderFor(root, today);
    tasks.forEach(function (task, index) { task._stableIndex = index; });
    tasks.sort(function (a, b) {
      var ai = todayOrder.has(a.id), bi = todayOrder.has(b.id);
      if (ai && bi && todayOrder.get(a.id) !== todayOrder.get(b.id)) return todayOrder.get(a.id) - todayOrder.get(b.id);
      if (ai !== bi) return ai ? -1 : 1;
      if (!ai && a.at && b.at && a.at !== b.at) return a.at - b.at;
      if (!ai && a.at && !b.at) return -1;
      if (!ai && !a.at && b.at) return 1;
      return a._stableIndex - b._stableIndex;
    });
    tasks.forEach(function (task, index) { task.dayOrder = index; delete task._stableIndex; });
    var calendar = calendarData(root, previous.sel || today);
    var done = {};
    tasks.forEach(function (task) {
      var nativeTask = tasksRoot.find(function (x) { return String(x.id) === task.id; });
      if (nativeTask && isDone(nativeTask, today)) done[task.id] = { s: task.at || 0, d: task.m };
    });
    var dates = weekKeys(today);
    var habits = arr(root.habits).filter(function (h) { return h && h.id != null && h.name != null; }).map(function (h) {
      var days = obj(h.days), w = dates.map(function (day) { return days[day] ? 1 : 0; });
      return {
        id: String(h.id), n: h.name, ic: h.icon || "star", c: h.color || COLORS[1],
        w: w, k: Number(settings.paceRT) || 1.4, cue: h.cue || "",
        freq: h.freq || "daily", kind: h.cat || "", steps: {
          bad: [h.tiny || "A small start", 2], ok: [h.plan || h.name, 10], great: [h.plan || h.name, 20],
        }, _weekKeys: dates.slice(), _native: true,
      };
    });
    var goalsRoot = arr(root.goals);
    var goals = goalsRoot.filter(function (g) { return g && g.id != null && g.title != null && !g.archived; }).map(function (g) {
      var stepTasks = tasksRoot.filter(function (t) { return t && String(t.goalId || "") === String(g.id) && !t.archived; });
      var steps = stepTasks.map(stepView), doneCount = steps.filter(function (s) { return !!s.done; }).length;
      var endDate = keyDate(g.end);
      var due = endDate ? endDate.toLocaleDateString(undefined, { weekday: "short", day: "numeric", month: "short" }) : "No date";
      var title = String(g.title);
      return {
        id: String(g.id), n: title, short: title.split(/\s+/).slice(0, 2).join(" "),
        p: steps.length ? Math.round(100 * doneCount / steps.length) : 0,
        c: g.color || COLORS[goalsRoot.indexOf(g) % COLORS.length], ic: g.icon || "flag",
        due: due, k: Number(settings.paceRT) || 1.4, kind: g.category || "other",
        pace: g.pace || "daily", start: g.start || null, end: g.end || null,
        steps: steps, _native: true,
      };
    });
    var todos = arr(root.todos).map(function (item, i) {
      if (typeof item === "string") return { id: "legacy-todo-" + i, t: item, m: 10, d: 0 };
      if (!item || typeof item !== "object") return null;
      return { id: item.id == null ? "legacy-todo-" + i : String(item.id), t: item.text || "", m: 10, d: item.done ? 1 : 0 };
    }).filter(Boolean);
    var feeling = obj(root.feelings)[today];
    var mood = feeling === "low" ? "bad" : feeling === "full" ? "great" : feeling === "steady" ? "ok" : (previous.mood || "ok");
    var notif = Object.assign({ nudge: 1, round: 1, loud: 0, buddy: 1, buffers: 1, starter: 1, celebrate: 1 }, clone(rawNotif));
    if (rawNotif.checkin !== undefined) notif.nudge = rawNotif.checkin ? 1 : 0;
    if (rawNotif.start !== undefined) notif.round = rawNotif.start ? 1 : 0;
    if (rawNotif.done !== undefined) notif.celebrate = rawNotif.done ? 1 : 0;
    var out = Object.assign({}, previous, {
      tasks: tasks, done: done, todo: todos, habits: habits, goals: goals,
      cal: calendar.cal, calDots: calendar.calDots,
      mood: mood, moodSet: !!feeling, name: settings.profileName || root.profileName || "",
      theme: appearance.theme || root.theme || previous.theme || "white",
      notif: notif, rt: Number(settings.paceRT) || 1.4,
      archived: arr(root.goals).filter(function (g) { return g && g.archived; }).map(function (g) {
        var steps = tasksRoot.filter(function (t) { return t && String(t.goalId || "") === String(g.id); }).map(stepView);
        var doneCount = steps.filter(function (s) { return !!s.done; }).length;
        var title = String(g.title || ""), endDate = keyDate(g.end);
        return {
          id: String(g.id), n: title, short: title.split(/\s+/).slice(0, 2).join(" "),
          p: steps.length ? Math.round(100 * doneCount / steps.length) : 0,
          c: g.color || COLORS[goalsRoot.indexOf(g) % COLORS.length], ic: g.icon || "flag",
          due: endDate ? endDate.toLocaleDateString(undefined, { weekday: "short", day: "numeric", month: "short" }) : "No date",
          k: Number(settings.paceRT) || 1.4, kind: g.category || "other", pace: g.pace || "daily",
          start: g.start || null, end: g.end || null, steps: steps, _native: true,
        };
      }),
      _todayKey: today,
    });
    return out;
  }

  function setDone(task, on, dayKey) {
    if (task.repeat) {
      var dates = arr(task.doneDates).slice(), at = dates.indexOf(dayKey);
      if (on && at < 0) dates.push(dayKey);
      if (!on && at >= 0) dates.splice(at, 1);
      task.doneDates = dates;
    } else {
      task.status = on ? "done" : "todo";
      task.doneOn = on ? dayKey : null;
    }
  }
  function mockDone(S, id) { return !!(S.done && Object.prototype.hasOwnProperty.call(S.done, id)); }
  function makeTask(item, dayKey, done) {
    var task = {
      id: String(item.id || makeId("task")), title: String(item.t || ""), date: item.date || item.day || dayKey,
      time: clock(item.at), durationMin: Math.max(1, Number(item.m) || 25),
      status: done ? "done" : "todo", priority: Number(item.tier) || 0,
      icon: item.ic || "flag", color: item.c || categoryColor(item.category) || COLORS[0], category: item.category || null, essential: !!item.essential,
      remind: Array.isArray(item.remind) ? clone(item.remind) : [5],
      steps: item.small ? [String(item.small)] : [], skipDates: [], doneDates: [],
    };
    if (item.goal) task.goalId = String(item.goal);
    if (item.repeat) task.repeat = item.repeat;
    if (item.g) task.fullVersion = String(item.g);
    if (item.small) task.minVersion = String(item.small);
    if (item.habitId) task.habitId = String(item.habitId);
    if (done) task.doneOn = dayKey;
    return task;
  }
  function makeId(prefix) {
    var random = Math.random().toString(36).slice(2, 9);
    return prefix + "-" + Date.now().toString(36) + "-" + random;
  }
  function goalPlanDays(start, end, pace) {
    var out = [], key = start, limit = 400;
    while (key <= end && limit-- > 0) {
      var wd = weekDay(key);
      if (pace !== "weekdays" || (wd >= 1 && wd <= 5)) {
        if (pace !== "three" || wd === 1 || wd === 3 || wd === 5) out.push(key);
      }
      key = addDays(key, 1);
    }
    return out;
  }
  function goalTaskDate(step, index, goal, today) {
    if (step && step._date && keyDate(step._date)) return step._date;
    var weeks = /in\s+(\d+)\s+weeks?/i.exec(String(goal.due || ""));
    var span = weeks ? Math.max(7, +weeks[1] * 7) : 30;
    var end = addDays(today, span), plan = goalPlanDays(today, end, goal.pace || "daily");
    var n = arr(goal.steps).length;
    if (!plan.length) return today;
    var slot = n < 2 ? 0 : Math.round(index * (plan.length - 1) / (n - 1));
    return plan[Math.min(plan.length - 1, slot)];
  }
  function weekStart(key) {
    var d = keyDate(key);
    if (!d) return key;
    d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
    return localKey(d);
  }
  function makeGoalTask(goal, step, index, today) {
    var title = String(step.t || step.title || "Goal step");
    var id = String(step._nativeTaskId || goal.id + "-step-" + (index + 1));
    step._nativeTaskId = id;
    return {
      id: id, title: title, date: goalTaskDate(step, index, goal, today), time: null,
      durationMin: Math.max(1, Number(step.m || step.durationMin) || 20),
      status: step.done ? "done" : "todo", category: goal.kind || "personal",
      goalId: String(goal.id), icon: goal.ic || "flag", color: goal.c || COLORS[0],
      steps: [title], minVersion: step.mv || "Just open it", fullVersion: step.fullVersion || "",
      priority: 1, skipDates: [], doneDates: [], weekStart: weekStart(goalTaskDate(step, index, goal, today)),
    };
  }
  function mapGoal(goal, today, existing) {
    var g = existing || {};
    g.id = String(goal.id); g.title = String(goal.n || goal.title || "");
    if (goal.start) g.start = goal.start;
    else if (!g.start) g.start = today;
    if (goal.end) g.end = goal.end;
    else if (!g.end && Array.isArray(goal.steps) && goal.steps.length) g.end = goalTaskDate(goal.steps[goal.steps.length - 1], goal.steps.length - 1, goal, today);
    if (goal.pace) g.pace = goal.pace;
    if (goal.kind) g.category = goal.kind;
    if (goal.ic) g.icon = goal.ic;
    return g;
  }
  function calendarIndex(state) {
    var index = new Map();
    Object.keys(obj(state && state.cal)).forEach(function (key) {
      arr(state.cal[key]).forEach(function (row) {
        if (!row) return;
        var id = String(row.instanceId || String(row.taskId || row.id || "") + "@" + key);
        index.set(id, { key: key, date: keyDate(row.date) ? row.date : key, row: row });
      });
    });
    return index;
  }
  function calendarOrder(state, key) {
    return arr(obj(state && state.cal)[key]).map(function (row) { return String(row && (row.taskId || row.id) || ""); }).filter(Boolean);
  }
  function applyCalendarFields(nativeTask, row, previous) {
    if (!nativeTask || !row || !previous) return;
    var categoryChanged = row.category !== previous.category;
    var cChanged = row.c !== previous.c, colorChanged = row.color !== previous.color;
    if (!categoryChanged && !cChanged && !colorChanged) return;
    if (categoryChanged) nativeTask.category = row.category || null;
    var color = cChanged ? row.c : colorChanged ? row.color : categoryChanged ? categoryColor(row.category) || row.c || row.color : row.c || row.color;
    nativeTask.color = color || COLORS[0];
  }
  function applyMovedRow(nativeTasks, source, row, from, to, copyId) {
    if (!source || !from || !to || from === to) return;
    if (!source.repeat) { source.date = to; return; }
    source.skipDates = arr(source.skipDates).slice();
    if (source.skipDates.indexOf(from) < 0) source.skipDates.push(from);
    var id = String(copyId || (row && (row.originalTaskId || row.oneOff) ? row.taskId || row.id : source.id + "-moved-" + to));
    if (id === String(source.id)) id = String(source.id) + "-moved-" + to;
    var copy = nativeTasks.find(function (task) { return task && String(task.id) === id; });
    if (!copy) { copy = clone(source); copy.id = id; nativeTasks.push(copy); }
    copy.date = to; copy.repeat = null; copy.skipDates = []; copy.doneDates = [];
    copy.status = row && row.done ? "done" : "todo";
    if (copy.status === "done") copy.doneOn = to;
    else if (Object.prototype.hasOwnProperty.call(copy, "doneOn")) copy.doneOn = null;
    if (row) {
      if (row.t !== undefined || row.title !== undefined) copy.title = String(row.t || row.title || "");
      if (row.ic !== undefined) copy.icon = row.ic || "flag";
      if (row.at !== undefined) copy.time = clock(row.at);
      if (row.m !== undefined) copy.durationMin = Math.max(1, Number(row.m) || 25);
      if (row.category !== undefined) copy.category = row.category || null;
      if (row.c !== undefined || row.color !== undefined) copy.color = row.c || row.color || COLORS[0];
    }
  }
  function patchMockTask(nativeTask, current, previous, today) {
    if (current.t !== previous.t) nativeTask.title = String(current.t || "");
    if (Number(current.m) !== Number(previous.m)) nativeTask.durationMin = Math.max(1, Number(current.m) || 25);
    if (Number(current.at) !== Number(previous.at)) nativeTask.time = clock(current.at);
    if (current.ic !== previous.ic) nativeTask.icon = current.ic || "flag";
    if (current.category !== previous.category) nativeTask.category = current.category || null;
    if (current.c !== previous.c) nativeTask.color = current.c || categoryColor(current.category) || COLORS[0];
    else if (current.category !== previous.category) nativeTask.color = categoryColor(current.category) || current.c || COLORS[0];
    if (current.repeat !== previous.repeat) nativeTask.repeat = current.repeat || null;
    if (!equal(current.remind, previous.remind)) nativeTask.remind = Array.isArray(current.remind) ? clone(current.remind) : [];
    if (current.essential !== previous.essential) nativeTask.essential = !!current.essential;
    if (current.small !== previous.small) nativeTask.minVersion = current.small || "";
    if (current.g !== previous.g) nativeTask.fullVersion = current.g || "";
    if (current.goal !== previous.goal) nativeTask.goalId = current.goal || null;
    if (!!current.parked !== !!previous.parked) nativeTask.status = current.parked ? "parked" : "todo";
  }
  function applyBack(root, S, prevS) {
    root = obj(root); S = obj(S); prevS = obj(prevS);
    var today = S._todayKey || prevS._todayKey || localKey();
    var hadTasks = Array.isArray(root.tasks), hadGoals = Array.isArray(root.goals);
    var hadHabits = Array.isArray(root.habits), hadTodos = Array.isArray(root.todos);
    var nativeTasks = arr(root.tasks);
    var prevTasks = arr(prevS.tasks), currentTasks = arr(S.tasks);
    var prevById = new Map(prevTasks.filter(function (t) { return t && t.id != null; }).map(function (t) { return [String(t.id), t]; }));
    var currentById = new Map(currentTasks.filter(function (t) { return t && t.id != null; }).map(function (t) { return [String(t.id), t]; }));
    var previousCalendar = calendarIndex(prevS), currentCalendar = calendarIndex(S), movedInstances = new Set();
    previousCalendar.forEach(function (before, instanceId) {
      var now = currentCalendar.get(instanceId);
      if (!now || now.date === before.date) return;
      var row = now.row, originalId = String(row.originalTaskId || before.row.originalTaskId || before.row.taskId || before.row.id || "");
      var source = nativeTasks.find(function (task) { return task && String(task.id) === originalId; });
      if (!source) return;
      var copyId = row.originalTaskId || row.oneOff ? String(row.taskId || row.id) : null;
      applyMovedRow(nativeTasks, source, row, before.date, now.date, copyId);
      movedInstances.add(originalId + "@" + before.date);
    });
    currentCalendar.forEach(function (now, instanceId) {
      var before = previousCalendar.get(instanceId);
      if (!before) return;
      var id = String(now.row.taskId || now.row.id || "");
      var nativeTask = nativeTasks.find(function (task) { return task && String(task.id) === id; });
      if (!nativeTask && now.row.originalTaskId) nativeTask = nativeTasks.find(function (task) { return task && String(task.id) === String(now.row.originalTaskId); });
      applyCalendarFields(nativeTask, now.row, before.row);
    });

    currentTasks.forEach(function (item) {
      var id = String(item.id), previous = prevById.get(id);
      var index = nativeTasks.findIndex(function (t) { return t && String(t.id) === id; });
      if (!previous || index < 0) {
        if (index >= 0) return;
        var added = makeTask(item, item.day || today, mockDone(S, id));
        nativeTasks.push(added);
        item._native = true; item._nativeDate = added.date;
        return;
      }
      var nativeTask = nativeTasks[index];
      var requestedDate = keyDate(item.date) ? item.date : keyDate(item.day) ? item.day : keyDate(item._nativeDate) ? item._nativeDate : null;
      var previousDate = keyDate(previous.date) ? previous.date : keyDate(previous._nativeDate) ? previous._nativeDate : nativeTask.date;
      if (requestedDate && requestedDate !== previousDate) {
        if (nativeTask.repeat) {
          var fromDate = previous.instanceDate || today, moveKey = id + "@" + fromDate;
          if (fromDate !== requestedDate && !movedInstances.has(moveKey)) {
            applyMovedRow(nativeTasks, nativeTask, {
              taskId: id + "-moved-" + requestedDate, id: id + "-moved-" + requestedDate,
              t: item.t, ic: item.ic, at: item.at, m: item.m, c: item.c,
              category: item.category, done: mockDone(S, id),
            }, fromDate, requestedDate, id + "-moved-" + requestedDate);
            movedInstances.add(moveKey);
          }
        } else nativeTask.date = requestedDate;
      }
      patchMockTask(nativeTask, item, previous, today);
      var wasDone = mockDone(prevS, id), nowDone = mockDone(S, id);
      if (wasDone !== nowDone) setDone(nativeTask, nowDone, today);
    });
    prevTasks.forEach(function (item) {
      if (!item || item.id == null || currentById.has(String(item.id))) return;
      var index = nativeTasks.findIndex(function (t) { return t && String(t.id) === String(item.id); });
      if (index < 0) return;
      var nativeTask = nativeTasks[index];
      if (nativeTask.repeat) {
        nativeTask.skipDates = arr(nativeTask.skipDates).filter(function (d) { return d !== today; });
        nativeTask.skipDates.push(today);
        nativeTask.doneDates = arr(nativeTask.doneDates).filter(function (d) { return d !== today; });
      } else nativeTasks.splice(index, 1);
    });

    var dayOrder = obj(root.dayOrder), orderChangedToday = false, anyOrderChanged = false;
    var calendarDays = new Set(Object.keys(obj(prevS.cal)).concat(Object.keys(obj(S.cal))));
    calendarDays.forEach(function (dayKey) {
      var wasOrder = calendarOrder(prevS, dayKey), nextOrder = calendarOrder(S, dayKey);
      if (equal(wasOrder, nextOrder)) return;
      dayOrder[dayKey] = nextOrder;
      anyOrderChanged = true;
      if (dayKey === today) orderChangedToday = true;
    });
    var wasTaskOrder = prevTasks.map(function (task) { return String(task && task.id || ""); }).filter(Boolean);
    var nextTaskOrder = currentTasks.map(function (task) { return String(task && task.id || ""); }).filter(Boolean);
    if (!orderChangedToday && !equal(wasTaskOrder, nextTaskOrder)) { dayOrder[today] = nextTaskOrder; anyOrderChanged = true; }
    if (anyOrderChanged) root.dayOrder = dayOrder;

    var rootGoals = arr(root.goals), prevGoals = arr(prevS.goals), currentGoals = arr(S.goals);
    var prevGoalsById = new Map(prevGoals.filter(function (g) { return g && g.id != null; }).map(function (g) { return [String(g.id), g]; }));
    var currentGoalIds = new Set(currentGoals.filter(function (g) { return g && g.id != null; }).map(function (g) { return String(g.id); }));
    currentGoals.forEach(function (goal) {
      if (!goal || goal.id == null) return;
      var id = String(goal.id), was = prevGoalsById.get(id);
      var goalIndex = rootGoals.findIndex(function (g) { return g && String(g.id) === id; });
      if (goalIndex < 0) {
        var nativeGoal = mapGoal(goal, today, null);
        rootGoals.push(nativeGoal);
        if (Array.isArray(goal.steps)) goal.steps.forEach(function (step, i) {
          var stepId = String(step._nativeTaskId || id + "-step-" + (i + 1));
          if (!nativeTasks.some(function (t) { return t && String(t.id) === stepId; })) nativeTasks.push(makeGoalTask(goal, step, i, today));
          else step._nativeTaskId = stepId;
        });
        goal._native = true;
        return;
      }
      var nativeGoal = rootGoals[goalIndex];
      if (!was) {
        if (nativeGoal.archived) {
          nativeGoal.archived = false;
          nativeTasks.forEach(function (t) { if (t && String(t.goalId || "") === id) t.archived = false; });
        }
        return;
      }
      if (goal.n !== was.n) nativeGoal.title = String(goal.n || "");
      if (goal.pace !== was.pace && goal.pace) nativeGoal.pace = goal.pace;
      if (goal.kind !== was.kind && goal.kind) nativeGoal.category = goal.kind;
      if (goal.ic !== was.ic && goal.ic) nativeGoal.icon = goal.ic;
      if (goal.start !== was.start && goal.start) nativeGoal.start = goal.start;
      if (goal.end !== was.end && goal.end) nativeGoal.end = goal.end;
      var wasSteps = new Map(arr(was.steps).map(function (step) { return [String(step._nativeTaskId || step.id), step]; }));
      arr(goal.steps).forEach(function (step) {
        var stepId = String(step._nativeTaskId || step.id || "");
        var oldStep = wasSteps.get(stepId);
        if (!oldStep || !!oldStep.done === !!step.done || !stepId) return;
        var task = nativeTasks.find(function (t) { return t && String(t.id) === stepId; });
        if (task) setDone(task, !!step.done, today);
      });
    });
    prevGoals.forEach(function (goal) {
      if (!goal || goal.id == null || currentGoalIds.has(String(goal.id))) return;
      var index = rootGoals.findIndex(function (g) { return g && String(g.id) === String(goal.id); });
      if (index < 0) return;
      var archived = arr(S.archived).some(function (g) { return g && String(g.id) === String(goal.id); });
      if (archived) {
        rootGoals[index].archived = true;
        nativeTasks.forEach(function (t) { if (t && String(t.goalId || "") === String(goal.id)) t.archived = true; });
      } else {
        rootGoals.splice(index, 1);
        nativeTasks = nativeTasks.filter(function (t) { return !t || String(t.goalId || "") !== String(goal.id); });
      }
    });

    var rootHabits = arr(root.habits), prevHabits = arr(prevS.habits), currentHabits = arr(S.habits);
    var prevHabitsById = new Map(prevHabits.filter(function (h) { return h && h.id != null; }).map(function (h) { return [String(h.id), h]; }));
    var currentHabitIds = new Set();
    currentHabits.forEach(function (habit, i) {
      if (!habit) return;
      if (!habit.id) habit.id = makeId("habit");
      var id = String(habit.id); currentHabitIds.add(id);
      var previous = prevHabitsById.get(id), at = rootHabits.findIndex(function (h) { return h && String(h.id) === id; });
      if (!previous || at < 0) {
        var days = {}, keys = arr(habit._weekKeys).length === 7 ? habit._weekKeys : weekKeys(today);
        arr(habit.w).forEach(function (on, n) { if (on) days[keys[n]] = true; });
        rootHabits.push({
          id: id, name: habit.n || "", icon: habit.ic || "star", days: days,
          plan: obj(habit.steps).ok ? habit.steps.ok[0] : "", tiny: obj(habit.steps).bad ? habit.steps.bad[0] : "",
          color: habit.c || COLORS[1], cat: habit.kind || "", freq: habit.freq || "daily",
          wdays: arr(habit.wdays), perDay: Number(habit.perDay) || 1, times: arr(habit.times), remind: !!habit.cue,
        });
        habit._native = true;
        return;
      }
      var nativeHabit = rootHabits[at];
      var fields = [["n", "name"], ["ic", "icon"], ["c", "color"], ["kind", "cat"], ["freq", "freq"], ["wdays", "wdays"], ["perDay", "perDay"], ["times", "times"]];
      fields.forEach(function (pair) {
        if (!equal(habit[pair[0]], previous[pair[0]])) nativeHabit[pair[1]] = habit[pair[0]];
      });
      if (!equal(obj(habit.steps).ok && habit.steps.ok[0], obj(previous.steps).ok && previous.steps.ok[0])) nativeHabit.plan = obj(habit.steps).ok ? habit.steps.ok[0] : "";
      if (!equal(obj(habit.steps).bad && habit.steps.bad[0], obj(previous.steps).bad && previous.steps.bad[0])) nativeHabit.tiny = obj(habit.steps).bad ? habit.steps.bad[0] : "";
      if (habit.cue !== previous.cue) nativeHabit.remind = !!habit.cue;
      var keysNow = arr(habit._weekKeys).length === 7 ? habit._weekKeys : weekKeys(today);
      var keysBefore = arr(previous._weekKeys).length === 7 ? previous._weekKeys : keysNow;
      var habitDays = obj(nativeHabit.days);
      for (var d = 0; d < 7; d++) {
        if (!!arr(habit.w)[d] === !!arr(previous.w)[d]) continue;
        var dayKey = keysNow[d] || keysBefore[d];
        if (!dayKey) continue;
        if (habit.w[d]) habitDays[dayKey] = true;
        else delete habitDays[dayKey];
      }
      nativeHabit.days = habitDays;
    });
    prevHabits.forEach(function (habit) {
      if (!habit || habit.id == null || currentHabitIds.has(String(habit.id))) return;
      var index = rootHabits.findIndex(function (h) { return h && String(h.id) === String(habit.id); });
      if (index >= 0) rootHabits.splice(index, 1);
    });

    var rootTodos = arr(root.todos), prevTodos = arr(prevS.todo), currentTodos = arr(S.todo);
    var prevTodosById = new Map(prevTodos.filter(function (t) { return t && t.id != null; }).map(function (t) { return [String(t.id), t]; }));
    var currentTodoIds = new Set();
    currentTodos.forEach(function (todo, i) {
      if (!todo) return;
      if (!todo.id) todo.id = makeId("todo");
      var id = String(todo.id); currentTodoIds.add(id);
      var previous = prevTodosById.get(id), at = rootTodos.findIndex(function (t) { return t && String(t.id) === id; });
      if (!previous) {
        rootTodos.unshift({ id: id, text: String(todo.t || ""), done: !!todo.d, calTaskId: null });
      } else if (at >= 0) {
        if (todo.t !== previous.t) rootTodos[at].text = String(todo.t || "");
        if (!!todo.d !== !!previous.d) rootTodos[at].done = !!todo.d;
      }
    });
    prevTodos.forEach(function (todo) {
      if (!todo || todo.id == null || currentTodoIds.has(String(todo.id))) return;
      rootTodos = rootTodos.filter(function (item) { return !item || String(item.id) !== String(todo.id); });
    });

    var settings = obj(root.settings), oldSettings = obj(prevS._settings), rawNotif = obj(settings.notif), oldNotif = obj(prevS.notif), nextNotif = obj(S.notif);
    if (S.name !== prevS.name) {
      settings.profileName = String(S.name || "");
      if (Object.prototype.hasOwnProperty.call(root, "profileName")) root.profileName = String(S.name || "");
    }
    if (S.theme !== prevS.theme) {
      settings.appearance = obj(settings.appearance);
      settings.appearance.theme = S.theme || "white";
      if (Object.prototype.hasOwnProperty.call(root, "theme")) root.theme = S.theme || "white";
    }
    if (Number(S.rt) !== Number(prevS.rt)) settings.paceRT = Number(S.rt) || 1.4;
    if (S.mood !== prevS.mood || !!S.moodSet !== !!prevS.moodSet) {
      var feelings = obj(root.feelings);
      if (S.moodSet) feelings[today] = S.mood === "bad" ? "low" : S.mood === "great" ? "full" : "steady";
      else delete feelings[today];
      root.feelings = feelings;
    }
    var notifPairs = { nudge: "checkin", round: "start", celebrate: "done" };
    Object.keys(nextNotif).forEach(function (key) {
      if (equal(nextNotif[key], oldNotif[key])) return;
      var nativeKey = notifPairs[key] || key;
      rawNotif[nativeKey] = ["checkin", "start", "done", "digest"].indexOf(nativeKey) >= 0 ? !!nextNotif[key] : nextNotif[key];
    });
    if (!equal(rawNotif, obj(settings.notif))) settings.notif = rawNotif;
    if (S.name !== prevS.name || S.theme !== prevS.theme || Number(S.rt) !== Number(prevS.rt) || !equal(nextNotif, oldNotif)) root.settings = settings;
    else if (root.settings && root.settings !== settings) root.settings = settings;
    if (hadTasks || nativeTasks.length) root.tasks = nativeTasks;
    if (hadGoals || rootGoals.length) root.goals = rootGoals;
    if (hadHabits || rootHabits.length) root.habits = rootHabits;
    if (hadTodos || rootTodos.length) root.todos = rootTodos;
    return root;
  }

  var timer = null, retryTimer = null, busy = false, changed = 0, pending = false, accountGeneration = 0;
  var fb = null, bridge = null, baseline = null, activeUid = null, loadedUid = null;
  var lastSeenAt = 0, deferred = null, lastDay = "";
  function readSeen() {
    try { return JSON.parse(localStorage.getItem(SEEN_KEY) || "{}"); } catch (_) { return {}; }
  }
  function writeSeen(uid, at) {
    if (!uid || !isFinite(at)) return;
    try {
      var cache = readSeen(); cache[uid] = Math.max(Number(cache[uid]) || 0, Number(at) || 0);
      var ids = Object.keys(cache);
      while (ids.length > 5) delete cache[ids.shift()];
      localStorage.setItem(SEEN_KEY, JSON.stringify(cache));
    } catch (_) {}
  }
  function stateRoot(doc) {
    if (!doc || typeof doc.stateJson !== "string") return {};
    try { return obj(JSON.parse(doc.stateJson)); } catch (_) { return {}; }
  }
  function serverStamp(doc, root) {
    return Math.max(Number(root.updatedAt) || 0, Date.parse(doc && doc.updatedAt || "") || 0);
  }
  function signedUid() {
    try { var session = fb && fb.session && fb.session(); return session && session.uid || null; } catch (_) { return null; }
  }
  function stateBusy() {
    var s = bridge && bridge.get ? bridge.get() : {};
    return !!(typeof document !== "undefined" && document.querySelector(".sheetbg")) || Object.keys(obj(s.doing)).length > 0;
  }
  function markSeen(uid, stamp) {
    lastSeenAt = Math.max(lastSeenAt, Number(stamp) || 0);
    writeSeen(uid, stamp);
  }
  function adopt(root, stamp, uid) {
    if (loadedUid === uid && (stateBusy() || pending || timer)) { deferred = { root: root, stamp: stamp, uid: uid }; return false; }
    var current = bridge.get ? bridge.get() : {};
    var next = toS(root, localKey(), blank(current));
    baseline = clone(next);
    bridge.set(next);
    loadedUid = uid;
    lastDay = localKey();
    deferred = null;
    markSeen(uid, stamp);
    if (bridge.render) bridge.render();
    return true;
  }
  function syncFromServer(force) {
    var uid = signedUid();
    if (!uid || !fb || !fb.fsGet) return Promise.resolve(false);
    if (activeUid !== uid) {
      accountGeneration++;
      if (timer) { clearTimeout(timer); timer = null; }
      if (retryTimer) { clearTimeout(retryTimer); retryTimer = null; }
      pending = false;
      activeUid = uid; loadedUid = null; baseline = null; deferred = null;
      lastSeenAt = Number(readSeen()[uid]) || 0;
    }
    var path = "users/" + uid + "/data/state";
    return fb.fsGet(path).then(function (doc) {
      if (uid !== signedUid()) return false;
      var root = stateRoot(doc), stamp = serverStamp(doc, root);
      var initial = loadedUid !== uid;
      if (initial || stamp > lastSeenAt || localKey() !== lastDay) {
        return adopt(root, stamp, uid);
      }
      return false;
    }).catch(function () { return false; });
  }
  function copyIds(from, to) {
    if (!from || !to) return;
    arr(from.habits).forEach(function (h, i) { if (to.habits && to.habits[i] && h && h.id && !to.habits[i].id) to.habits[i].id = h.id; });
    arr(from.todo).forEach(function (t, i) { if (to.todo && to.todo[i] && t && t.id && !to.todo[i].id) to.todo[i].id = t.id; });
    arr(from.goals).forEach(function (g, i) {
      if (!to.goals || !to.goals[i] || !g || !Array.isArray(g.steps)) return;
      arr(g.steps).forEach(function (step, j) {
        var dest = arr(to.goals[i].steps)[j];
        if (dest && step._nativeTaskId && !dest._nativeTaskId) dest._nativeTaskId = step._nativeTaskId;
      });
    });
  }
  function flush() {
    if (busy || !pending || !fb || !fb.fsGet || !fb.fsSet) return Promise.resolve(false);
    var uid = signedUid();
    if (!uid || loadedUid !== uid) return Promise.resolve(false);
    if (timer) { clearTimeout(timer); timer = null; }
    if (retryTimer) { clearTimeout(retryTimer); retryTimer = null; }
    var snapshot = clone(bridge.get ? bridge.get() : {}), base = clone(baseline || {}), seq = changed;
    var generation = accountGeneration;
    busy = true; pending = false;
    var path = "users/" + uid + "/data/state";
    return fb.fsGet(path).then(function (doc) {
      if (generation !== accountGeneration || uid !== signedUid()) throw new Error("Account changed during save");
      var root = stateRoot(doc);
      applyBack(root, snapshot, base);
      root.updatedAt = Date.now();
      var iso = new Date(root.updatedAt).toISOString();
      return fb.fsSet(path, { stateJson: JSON.stringify(root), updatedAt: iso }).then(function () {
        if (generation !== accountGeneration || uid !== signedUid()) return false;
        var live = bridge.get && bridge.get();
        copyIds(snapshot, live);
        markSeen(uid, root.updatedAt);
        loadedUid = uid;
        lastDay = localKey();
        if (changed !== seq) {
          baseline = clone(snapshot);
          pending = true;
        } else if (stateBusy()) {
          baseline = clone(snapshot);
          deferred = { root: clone(root), stamp: root.updatedAt, uid: uid };
        } else {
          var next = toS(root, localKey(), live || snapshot);
          baseline = clone(next);
          bridge.set(next);
          if (bridge.render) bridge.render();
        }
        return true;
      });
    }).catch(function () {
      if (generation !== accountGeneration) return false;
      pending = true;
      if (retryTimer) clearTimeout(retryTimer);
      retryTimer = setTimeout(function () { retryTimer = null; flush(); }, 5000);
      return false;
    }).then(function (result) {
      busy = false;
      if (pending && !retryTimer && !timer) setTimeout(flush, 0);
      return result;
    }, function (error) {
      busy = false;
      if (generation === accountGeneration) {
        pending = true;
        if (!retryTimer) retryTimer = setTimeout(function () { retryTimer = null; flush(); }, 5000);
      }
      return false;
    });
  }
  function blank(s) {
    return Object.assign({}, s || {}, { tasks: [], todo: [], habits: [], goals: [], cal: {}, calDots: {}, done: {}, doing: {} });
  }
  function save() {
    // Never write before this account's own data has been loaded (demo data must never reach a real account).
    if (!signedUid() || loadedUid !== signedUid()) return;
    changed++;
    pending = true;
    if (timer) clearTimeout(timer);
    timer = setTimeout(function () { timer = null; flush(); }, 800);
  }
  function retryNow() {
    if (retryTimer) { clearTimeout(retryTimer); retryTimer = null; }
    if (pending && !busy) flush();
  }
  function onSafeRefresh() {
    if (deferred && !stateBusy() && !pending && !timer) {
      var queued = deferred; adopt(queued.root, queued.stamp, queued.uid); return;
    }
    if (typeof document !== "undefined" && document.visibilityState === "hidden") return;
    var day = localKey();
    if (day !== lastDay) syncFromServer(true);
    else syncFromServer(false);
  }
  function wrapSignIn(method) {
    if (!fb || typeof fb[method] !== "function" || fb[method]._paceWrapped) return;
    var original = fb[method];
    var wrapped = function () {
      var result = original.apply(this, arguments);
      if (bridge.set && bridge.get) { baseline = null; bridge.set(blank(bridge.get())); }
      return Promise.resolve(result).then(function (value) {
        return syncFromServer(true).then(function () { return value; });
      });
    };
    wrapped._paceWrapped = true; fb[method] = wrapped;
  }
  function attach(firebase, callbacks) {
    fb = firebase; bridge = callbacks || {};
    if (!fb || !bridge.get || !bridge.set) return;
    baseline = clone(bridge.get());
    ["emailSignIn", "emailSignUp", "googleSignIn", "appleSignIn"].forEach(wrapSignIn);
    var uid = signedUid();
    if (uid) { bridge.set(blank(bridge.get())); baseline = clone(bridge.get()); syncFromServer(true); }
    if (typeof window !== "undefined") {
      window.addEventListener("focus", onSafeRefresh);
      window.addEventListener("online", retryNow);
      document.addEventListener("visibilitychange", onSafeRefresh);
      setInterval(function () {
        if (document.visibilityState !== "hidden") onSafeRefresh();
      }, 30000);
      setInterval(function () {
        var nowUid = signedUid();
        if (nowUid !== activeUid) syncFromServer(true);
        if (pending && !busy && (!retryTimer || navigator.onLine !== false)) retryNow();
      }, 3000);
    }
  }

  return {
    toS: toS,
    applyBack: applyBack,
    diff: applyBack,
    repeatMatches: matchesRepeat,
    weekKeys: weekKeys,
    attach: attach,
    save: save,
    syncNow: flush,
  };
});
