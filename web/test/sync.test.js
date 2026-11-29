const assert = require('node:assert/strict');
const PaceData = require('../src/pace-sync.js');

const today = '2026-11-25'; // Wednesday
const original = {
  schemaVersion: 17,
  futureRoot: { keep: true, nested: ['untouched', 4] },
  profileName: 'Rae',
  settings: {
    profileName: 'Rae',
    checkinTime: '08:15',
    wakeTime: '07:00',
    windTime: '22:00',
    paceRT: 1.65,
    appearance: { theme: 'dark', photo: 'keep-this', futureLook: 9 },
    notif: { checkin: false, start: true, setup: 7, digest: true, digestTimes: ['12:30'], done: false, doneTime: '20:00', futureBell: 'soft' },
    futureSetting: { mode: 'kind' },
  },
  tasks: [
    { id: 'plain', title: 'Read notes', date: today, time: '09:30', durationMin: 40, status: 'todo', category: 'school', goalId: null, steps: ['Open notebook'], skipDates: [], doneDates: [], repeat: null, icon: 'book', color: '#5b6bd5', essential: false, priority: 2, minVersion: 'One line', fullVersion: 'Full chapter', ownerOnly: { untouched: 1 } },
    { id: 'daily', title: 'Take medicine', date: '2026-11-23', time: '08:00', durationMin: 10, status: 'todo', repeat: 'every day', category: 'health', icon: 'pill', skipDates: [], doneDates: [today], doneOn: null, futureTaskKey: 'daily-keep' },
    { id: 'skipped', title: 'Skip occurrence', date: '2026-11-23', time: null, durationMin: 5, status: 'todo', repeat: 'every day', skipDates: [today], doneDates: [] },
    { id: 'weekdays', title: 'Stretch', date: '2026-11-23', time: null, durationMin: 8, status: 'todo', repeat: 'days:1,3', skipDates: [], doneDates: [] },
    { id: 'old-repeat', title: 'Old one-off', date: '2026-11-20', time: null, durationMin: 20, status: 'todo', repeat: null, skipDates: [], doneDates: [] },
    { id: 'step-old', title: 'Gather notes', date: today, time: null, durationMin: 20, status: 'todo', category: 'school', goalId: 'goal-old', steps: ['Gather notes'], minVersion: 'Find one page', skipDates: [], doneDates: [], weekStart: '2026-11-23', stepExtra: 'preserve' },
  ],
  goals: [{ id: 'goal-old', title: 'Finish my class project', start: '2026-11-23', end: '2026-12-20', pace: 'weekdays', category: 'school', sharedGoalId: 'shared-1', icon: 'book', goalExtra: { stay: true } }],
  habits: [
    { id: 'habit-old', name: 'Drink water', icon: 'drop', days: { '2026-11-23': true, '2026-11-25': false }, plan: 'Drink a glass', tiny: 'One sip', color: '#8cc5b0', cat: 'health', freq: 'daily', wdays: [], perDay: 1, times: [], remind: true, habitExtra: 'keep' },
  ],
  todos: [{ id: 'todo-old', text: 'Call the bank', done: false, calTaskId: null, todoExtra: 3 }],
  feelings: { [today]: 'full', '2026-11-24': 'steady' },
  dayOrder: { [today]: ['plain'] },
  welcomed: true,
  futureCollection: [{ opaque: 'do not touch' }],
};

const clone = value => JSON.parse(JSON.stringify(value));
const root = clone(original);
const before = PaceData.toS(root, today);

assert.equal(before.name, 'Rae');
assert.equal(before.theme, 'dark');
assert.equal(before.rt, 1.65);
assert.equal(before.mood, 'great');
assert.equal(before.moodSet, true);
assert.deepEqual(before.habits[0].w, [1, 0, 0, 0, 0, 0, 0]);
assert.deepEqual(before._todayKey, today);
assert.ok(before.tasks.some(task => task.id === 'daily'));
assert.ok(before.done.daily, 'repeat doneDates marks today done');
assert.ok(before.tasks.some(task => task.id === 'weekdays'), 'days:1,3 includes Wednesday');
assert.ok(!before.tasks.some(task => task.id === 'skipped'), 'skipDates hides that occurrence');
assert.ok(!before.tasks.some(task => task.id === 'old-repeat'), 'one-off task outside today is hidden');
assert.equal(before.goals[0].steps[0].id, 'step-old');
const plainBefore = before.tasks.find(task => task.id === 'plain');
assert.equal(plainBefore.category, 'school');
assert.equal(plainBefore.c, '#5b6bd5');
assert.deepEqual(plainBefore.remind, []);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 days' }, '2026-11-27'), true);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 days;count=2' }, '2026-11-25'), true);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 days;count=2' }, '2026-11-27'), false);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 days;until=2026-11-26' }, '2026-11-27'), false);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 weeks;days:1,3' }, '2026-11-25'), true);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 weeks;days:1,3' }, '2026-12-02'), false);
assert.equal(PaceData.repeatMatches({ date: '2026-11-23', repeat: 'every 2 weeks;days:1,3' }, '2026-12-07'), true);
assert.equal(PaceData.repeatMatches({ date: '2026-01-31', repeat: 'every 2 months;count=2' }, '2026-03-31'), true);
assert.equal(PaceData.repeatMatches({ date: '2026-01-31', repeat: 'every 2 months;count=2' }, '2026-05-31'), false);
assert.equal(PaceData.repeatMatches({ date: '2026-01-31', repeat: 'every month' }, '2026-02-28'), true);
const extendedRoot = clone(original);
extendedRoot.tasks.push({ id: 'extended', title: 'Water the garden', date: '2026-11-23', time: '10:00', durationMin: 15, status: 'todo', category: 'family', color: '#F2A04B', repeat: 'every 2 days;until=2026-12-01', remind: [5], skipDates: [], doneDates: [] });
const extended = PaceData.toS(extendedRoot, today).tasks.find(task => task.id === 'extended');
assert.equal(extended.category, 'family');
assert.equal(extended.c, '#F2A04B');
assert.equal(extended.repeat, 'every 2 days;until=2026-12-01');
assert.deepEqual(extended.remind, [5]);

// No edits means unknown root, settings, task, goal, habit, and todo keys survive.
PaceData.applyBack(root, clone(before), clone(before));
assert.deepEqual(root.futureRoot, original.futureRoot);
assert.deepEqual(root.settings.futureSetting, original.settings.futureSetting);
assert.deepEqual(root.settings.appearance, original.settings.appearance);
assert.equal(root.settings.notif.futureBell, 'soft');
assert.equal(root.tasks.find(task => task.id === 'plain').ownerOnly.untouched, 1);
assert.equal(root.goals[0].goalExtra.stay, true);
assert.equal(root.habits[0].habitExtra, 'keep');
assert.equal(root.todos[0].todoExtra, 3);
const emptyRoot = { futureOnly: 'preserve' };
const emptyState = PaceData.toS(emptyRoot, today);
PaceData.applyBack(emptyRoot, emptyState, clone(emptyState));
assert.deepEqual(emptyRoot, { futureOnly: 'preserve' }, 'unchanged roots gain no empty arrays');

const changed = clone(before);
changed.done.plain = { s: 570, d: 40 };
changed.done.daily = { s: 480, d: 10 };
changed.habits[0].w[2] = 1;
changed.todo[0].d = 1;
changed.tasks.find(task => task.id === 'plain').category = 'family';
changed.tasks.find(task => task.id === 'plain').c = '#F2A04B';
changed.tasks.find(task => task.id === 'weekdays').repeat = 'every 2 weeks;days:1,3;count=4';
changed.tasks.find(task => task.id === 'plain').remind = [5];
changed.tasks.push({ id: 'new-task', t: 'Water the plants', ic: 'drop', at: 600, m: 15, tier: 1, c: '#35704e', category: 'home', repeat: 'every 2 days;until=2026-12-01', remind: [5], day: '2026-11-27', small: 'Fill the jug', fixed: 1 });
changed.tasks.push({ id: 'default-reminder', t: 'Put out the bins', ic: 'flag', at: 0, m: 10, tier: 1, c: '#7A8699', day: today });
changed.goals.push({
  id: 'goal-new', n: 'Learn the guitar', short: 'Learn guitar', kind: 'personal',
  pace: 'weekdays', p: 0, c: '#6b5bb0', ic: 'music', due: 'in 2 weeks',
  steps: [
    { id: 'mock-step-a', t: 'Tune the guitar', m: 15, mv: 'Find the tuner', done: 0 },
    { id: 'mock-step-b', t: 'Learn one chord', m: 20, mv: 'Hold the guitar', done: 0 },
  ],
});
changed.habits.push({ n: 'Walk outside', ic: 'walk', c: '#35704e', w: [0, 0, 1, 0, 0, 0, 0], freq: 'daily', kind: 'health', cue: 'After lunch', steps: { bad: ['Step out'], ok: ['Walk for ten'], great: ['Walk for thirty'] } });
changed.todo.push({ t: 'Book a checkup', m: 10, d: 0 });
changed.name = 'Rae N.';
changed.theme = 'white';
changed.rt = 1.8;
changed.mood = 'bad';
changed.moodSet = true;
changed.notif.nudge = 1;

PaceData.applyBack(root, changed, clone(before));
const plain = root.tasks.find(task => task.id === 'plain');
assert.equal(plain.status, 'done');
assert.equal(plain.doneOn, today);
assert.equal(plain.category, 'family');
assert.equal(plain.color, '#F2A04B');
assert.equal(plain.repeat, null);
assert.deepEqual(plain.remind, [5]);
assert.equal(root.tasks.find(task => task.id === 'weekdays').repeat, 'every 2 weeks;days:1,3;count=4');
assert.equal(plain.ownerOnly.untouched, 1);
const daily = root.tasks.find(task => task.id === 'daily');
assert.ok(daily.doneDates.includes(today), 'repeat tick adds today to doneDates');
assert.equal(daily.futureTaskKey, 'daily-keep');
const newTask = root.tasks.find(task => task.id === 'new-task');
assert.deepEqual({ id: newTask.id, date: newTask.date, time: newTask.time, durationMin: newTask.durationMin, status: newTask.status }, {
  id: 'new-task', date: '2026-11-27', time: '10:00', durationMin: 15, status: 'todo',
});
assert.equal(newTask.category, 'home');
assert.equal(newTask.color, '#35704e');
assert.equal(newTask.repeat, 'every 2 days;until=2026-12-01');
assert.deepEqual(newTask.remind, [5]);
assert.deepEqual(root.tasks.find(task => task.id === 'default-reminder').remind, [5]);
const newGoal = root.goals.find(goal => goal.id === 'goal-new');
assert.equal(newGoal.title, 'Learn the guitar');
assert.equal(newGoal.category, 'personal');
const newGoalSteps = root.tasks.filter(task => task.goalId === 'goal-new');
assert.equal(newGoalSteps.length, 2);
assert.ok(newGoalSteps.every(task => task.date >= today && task.status === 'todo'));
assert.ok(newGoalSteps.every(task => ![0, 6].includes(new Date(task.date + 'T12:00:00').getDay())), 'weekdays pace avoids weekends');
assert.ok(newGoalSteps.every(task => task.id.startsWith('goal-new-step-')));
const habitOld = root.habits.find(habit => habit.id === 'habit-old');
assert.equal(habitOld.days[today], true, 'habit tick writes days[dayKey]');
assert.equal(habitOld.habitExtra, 'keep');
const habitNew = root.habits.find(habit => habit.name === 'Walk outside');
assert.ok(habitNew.id);
assert.equal(habitNew.days['2026-11-25'], true);
assert.equal(habitNew.name, 'Walk outside');
assert.equal(root.todos.find(todo => todo.id === 'todo-old').done, true);
const addedTodo = root.todos.find(todo => todo.text === 'Book a checkup');
assert.ok(addedTodo && addedTodo.id && addedTodo.done === false);
assert.equal(root.settings.profileName, 'Rae N.');
assert.equal(root.settings.appearance.theme, 'white');
assert.equal(root.settings.paceRT, 1.8);
assert.equal(root.settings.notif.checkin, true);
assert.equal(root.settings.notif.futureBell, 'soft');
assert.equal(root.feelings[today], 'low');
assert.deepEqual(root.futureRoot, original.futureRoot);
assert.deepEqual(root.futureCollection, original.futureCollection);

const deleteRoot = clone(original);
const deleteBefore = PaceData.toS(deleteRoot, today);
const deleteAfter = clone(deleteBefore);
deleteAfter.tasks = deleteAfter.tasks.filter(task => task.id !== 'plain' && task.id !== 'daily');
PaceData.applyBack(deleteRoot, deleteAfter, clone(deleteBefore));
assert.ok(!deleteRoot.tasks.some(task => task.id === 'plain'), 'deleting a one-off removes its native task');
assert.ok(deleteRoot.tasks.find(task => task.id === 'daily').skipDates.includes(today), 'deleting a repeat skips only today');
assert.ok(!deleteRoot.tasks.find(task => task.id === 'daily').doneDates.includes(today));

const parkRoot = clone(original);
const parkBefore = PaceData.toS(parkRoot, today);
const parkAfter = clone(parkBefore);
parkAfter.tasks.find(task => task.id === 'plain').parked = 1;
PaceData.applyBack(parkRoot, parkAfter, clone(parkBefore));
assert.equal(parkRoot.tasks.find(task => task.id === 'plain').status, 'parked');

const yearState = PaceData.toS(extendedRoot, today, { view: 'year', sel: today });
assert.equal(Object.keys(yearState.cal).length, 1095, 'Year view has three full years of day rows');
assert.ok(yearState.cal['2025-01-01'] && yearState.cal['2027-12-31'], 'calendar includes full years around selection');
assert.ok(Array.isArray(yearState.calDots['2027-12-31']), 'every calendar day has a dot entry');
assert.ok(yearState.cal[today].some(row => row.taskId === 'extended'), 'custom repeat expands into calendar rows');
assert.ok(yearState.cal['2026-12-01'].some(row => row.taskId === 'extended'));
assert.ok(!yearState.cal['2026-12-02'].some(row => row.taskId === 'extended'), 'custom until date bounds calendar dots');
const paletteState = PaceData.toS({ tasks: [{ id: 'palette', title: 'Health visit', date: today, category: 'health' }] }, today);
assert.deepEqual(paletteState.calDots[today], ['#E86F6F'], 'calendar dots use category color when task color is absent');

const moveRoot = clone(original);
const moveBefore = PaceData.toS(moveRoot, today);
const moveAfter = clone(moveBefore);
const movedOneOff = moveAfter.cal[today].find(row => row.taskId === 'plain');
moveAfter.cal[today] = moveAfter.cal[today].filter(row => row.taskId !== 'plain');
moveAfter.cal['2026-11-28'].push(Object.assign({}, movedOneOff, { date: '2026-11-28' }));
moveAfter.tasks.find(task => task.id === 'plain').date = '2026-11-28';
PaceData.applyBack(moveRoot, moveAfter, clone(moveBefore));
assert.equal(moveRoot.tasks.find(task => task.id === 'plain').date, '2026-11-28', 'calendar row move writes native date');
assert.ok(moveRoot.dayOrder[today] && !moveRoot.dayOrder[today].includes('plain'), 'source day order removes moved task');
assert.ok(moveRoot.dayOrder['2026-11-28'].includes('plain'), 'destination day order includes moved task');

const directMoveRoot = clone(original);
const directMoveBefore = PaceData.toS(directMoveRoot, today);
const directMoveAfter = clone(directMoveBefore);
directMoveAfter.tasks.find(task => task.id === 'plain').date = '2026-11-29';
PaceData.applyBack(directMoveRoot, directMoveAfter, clone(directMoveBefore));
assert.equal(directMoveRoot.tasks.find(task => task.id === 'plain').date, '2026-11-29', 'S.tasks date change writes native task date');

const repeatingMoveRoot = clone(original);
const repeatingMoveBefore = PaceData.toS(repeatingMoveRoot, today);
const repeatingMoveAfter = clone(repeatingMoveBefore);
const repeatedRow = repeatingMoveAfter.cal[today].find(row => row.taskId === 'daily');
repeatingMoveAfter.cal[today] = repeatingMoveAfter.cal[today].filter(row => row.taskId !== 'daily');
repeatingMoveAfter.cal['2026-11-27'].push(Object.assign({}, repeatedRow, {
  id: 'daily-moved-2026-11-27', taskId: 'daily-moved-2026-11-27',
  originalTaskId: 'daily', oneOff: true, movedFrom: today, date: '2026-11-27', repeat: null,
}));
PaceData.applyBack(repeatingMoveRoot, repeatingMoveAfter, clone(repeatingMoveBefore));
assert.ok(repeatingMoveRoot.tasks.find(task => task.id === 'daily').skipDates.includes(today), 'moving repeat skips original day');
const repeatedCopy = repeatingMoveRoot.tasks.find(task => task.id === 'daily-moved-2026-11-27');
assert.equal(repeatedCopy.date, '2026-11-27');
assert.equal(repeatedCopy.repeat, null, 'repeat move creates a one-off task');

const directRepeatRoot = clone(original);
const directRepeatBefore = PaceData.toS(directRepeatRoot, today);
const directRepeatAfter = clone(directRepeatBefore);
directRepeatAfter.tasks.find(task => task.id === 'daily').date = '2026-11-28';
PaceData.applyBack(directRepeatRoot, directRepeatAfter, clone(directRepeatBefore));
assert.ok(directRepeatRoot.tasks.find(task => task.id === 'daily').skipDates.includes(today));
assert.equal(directRepeatRoot.tasks.find(task => task.id === 'daily-moved-2026-11-28').date, '2026-11-28');

const categoryRoot = clone(original);
const categoryBefore = PaceData.toS(categoryRoot, today);
const categoryAfter = clone(categoryBefore);
const categoryRow = categoryAfter.cal[today].find(row => row.taskId === 'plain');
categoryRow.category = 'family';
PaceData.applyBack(categoryRoot, categoryAfter, clone(categoryBefore));
assert.equal(categoryRoot.tasks.find(task => task.id === 'plain').category, 'family', 'calendar category writes to native task');
assert.equal(categoryRoot.tasks.find(task => task.id === 'plain').color, '#F2A04B', 'calendar category selects its native color');

const colorRoot = clone(original);
const colorBefore = PaceData.toS(colorRoot, today);
const colorAfter = clone(colorBefore);
const colorRow = colorAfter.cal[today].find(row => row.taskId === 'plain');
colorRow.c = '#123456'; colorRow.color = '#123456';
PaceData.applyBack(colorRoot, colorAfter, clone(colorBefore));
assert.equal(colorRoot.tasks.find(task => task.id === 'plain').color, '#123456', 'calendar color writes to native task');

const orderRoot = clone(original);
const orderBefore = PaceData.toS(orderRoot, today);
const orderAfter = clone(orderBefore);
orderAfter.cal[today].reverse();
const expectedDayOrder = orderAfter.cal[today].map(row => row.taskId);
PaceData.applyBack(orderRoot, orderAfter, clone(orderBefore));
assert.deepEqual(orderRoot.dayOrder[today], expectedDayOrder, 'calendar order writes task ids to root.dayOrder');
const orderRoundTrip = PaceData.toS(orderRoot, today);
assert.deepEqual(orderRoundTrip.cal[today].map(row => row.taskId), expectedDayOrder, 'root.dayOrder restores calendar order');

console.log('sync round-trip tests passed');
