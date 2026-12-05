// Reminders, next-set suggestions, the training calendar and the weekly summary.
import 'package:flutter_test/flutter_test.dart';
import 'package:meet_prep_log/core/models.dart';
import 'package:meet_prep_log/core/notify.dart';
import 'package:meet_prep_log/core/store.dart';

ExerciseSlot squat({String rpe = '8', double pct = 0.8, int sets = 3}) => ExerciseSlot(
      id: 'sq',
      defId: 'squat',
      name: 'Squat',
      lift: 'squat',
      pctOf: 'squat',
      barbell: true,
      plan: [for (var i = 0; i < sets; i++) PlannedSet(pct: pct, reps: '3', rpe: rpe)],
    );

ExerciseSlot bench() => ExerciseSlot(id: 'bp', defId: 'bench', name: 'Bench', lift: 'bench', pctOf: 'bench', barbell: true);
ExerciseSlot pull() => ExerciseSlot(id: 'dl', defId: 'deadlift', name: 'Deadlift', lift: 'deadlift', pctOf: 'deadlift');

AppStore storeWith(List<Workout> workouts, {String start = '2026-11-30'}) {
  final s = AppStore();
  s.profile.maxes['squat'] = 200;
  final p = Program(id: 'p1', templateId: 'custom', name: 'Test', level: 'custom', weeks: 4, start: start, workouts: workouts);
  s.programs.add(p);
  s.activeId = p.id;
  return s;
}

void main() {
  group('next-set suggestion', () {
    late AppStore store;
    late Workout w;
    late ExerciseSlot s;

    setUp(() {
      s = squat();
      w = Workout(id: 'w1', week: 1, title: 'Squat day', date: '2026-12-04', exercises: [s]);
      store = storeWith([w]);
    });

    void log(int i, {String kg = '160', String rpe = '', int status = 0}) {
      store.setSetValue('w1', 'sq', i, 'w', kg);
      store.setSetValue('w1', 'sq', i, 'r', '3');
      store.setSetValue('w1', 'sq', i, 'rpe', rpe);
      for (var k = 0; k < status; k++) {
        store.cycleSetStatus('w1', 'sq', i);
      }
    }

    test('1 RPE over plan: about 2.5% lighter', () {
      log(0, rpe: '9');
      final tip = store.nextSetSuggestion(w, s, 0)!;
      expect(tip.current, 160);
      expect(tip.kg, 155); // 156 rounded to the plate step
      expect(tip.next, 1);
    });

    test('1.5+ RPE over plan or a missed set: about 5% lighter', () {
      log(0, rpe: '9.5');
      expect(store.nextSetSuggestion(w, s, 0)!.kg, 152.5);
      log(0, rpe: '', status: 2);
      expect(store.nextSetSuggestion(w, s, 0)!.reason, 'missed');
    });

    test('easier than planned: heavier', () {
      log(0, rpe: '6.5');
      expect(store.nextSetSuggestion(w, s, 0)!.kg, 167.5);
    });

    test('on plan, last set, or next set already done: nothing', () {
      log(0, rpe: '8');
      expect(store.nextSetSuggestion(w, s, 0), isNull);
      log(2, rpe: '10');
      expect(store.nextSetSuggestion(w, s, 2), isNull);
      log(0, rpe: '9');
      log(1, rpe: '9');
      expect(store.nextSetSuggestion(w, s, 0), isNull);
    });

    test('a weight typed by hand is left alone; filled targets are not', () {
      log(0, rpe: '9');
      store.setSetValue('w1', 'sq', 1, 'w', '150');
      expect(store.nextSetSuggestion(w, s, 0), isNull);
      store.setSetValue('w1', 'sq', 1, 'w', '160'); // what "Fill targets" puts there
      expect(store.nextSetSuggestion(w, s, 0), isNotNull);
    });

    test('using it fills the next set; closing it hides it', () {
      log(0, rpe: '9');
      final tip = store.nextSetSuggestion(w, s, 0)!;
      store.useSetSuggestion('w1', 'sq', tip);
      expect(s.log[1].w, '155');
      store.setSetValue('w1', 'sq', 1, 'w', '');
      store.dismissSetSuggestion('w1', 'sq', 1);
      expect(store.nextSetSuggestion(w, s, 0), isNull);
    });
  });

  group('reminders', () {
    final now = DateTime(2026, 12, 4, 7, 0);

    AppStore withPlan() {
      final store = storeWith([
        Workout(id: 'a', week: 1, title: 'Squat day', date: '2026-12-04', exercises: [squat()]),
        Workout(id: 'b', week: 1, title: 'Pull day', date: '2026-12-06', exercises: [bench(), pull()]),
        Workout(id: 'c', week: 1, title: 'Old', date: '2026-12-03', exercises: [squat()]),
        Workout(id: 'd', week: 1, title: 'Done', date: '2026-12-05', exercises: [squat()], completed: true),
        Workout(id: 'e', week: 4, title: 'Far', date: '2026-12-30', exercises: [squat()]),
      ]);
      store.notify.workouts = true;
      return store;
    }

    test('one per upcoming training day, naming its lifts', () {
      final r = planReminders(withPlan(), now, 'en');
      expect(r.map((x) => x.title), ['Squat day today', 'Bench & Deadlift day today']);
      expect(r.first.when, DateTime(2026, 12, 4, 8, 0));
      expect(r.first.body, 'Squat day · 1 exercises');
    });

    test('today is skipped once the reminder time has passed', () {
      final r = planReminders(withPlan(), DateTime(2026, 12, 4, 9, 0), 'en');
      expect(r.map((x) => x.title), ['Bench & Deadlift day today']);
    });

    test('nothing when turned off', () {
      final store = withPlan()..notify.workouts = false;
      expect(planReminders(store, now, 'en'), isEmpty);
    });

    test('meet countdown with a 24-hour weigh-in', () {
      final store = storeWith([]);
      store.notify.meet = true;
      store.notify.minuteOfDay = 18 * 60;
      store.meets.add(Meet(id: 'm', name: 'Open', date: '2026-12-11', weighIn: '24h'));
      final r = planReminders(store, now, 'en');
      expect(r.map((x) => (x.when, x.title)), [
        (DateTime(2026, 12, 4, 18), 'Open in 7 days'),
        (DateTime(2026, 12, 7, 18), 'Weigh-in in 3 days'), // weigh-in is Dec 10
        (DateTime(2026, 12, 10, 18), 'Open is tomorrow'),
        (DateTime(2026, 12, 11, 18), 'Meet day. Good luck.'),
      ]);
      expect(r[2].body, startsWith('Weigh-in is today'));
    });

    test('Arabic text', () {
      final r = planReminders(withPlan(), now, 'ar');
      expect(r.first.title, 'اليوم يوم سكوات');
    });
  });

  group('training calendar and week summary', () {
    test('volume per day, misses only in the active program', () {
      final done = Workout(id: 'a', week: 1, title: 'A', date: '2026-12-01', exercises: [squat()]);
      final store = storeWith([
        done,
        Workout(id: 'b', week: 1, title: 'B', date: '2026-12-02', exercises: [squat()]),
        Workout(id: 'c', week: 1, title: 'C', date: '2099-01-01', exercises: [squat()]),
      ]);
      store.setSetValue('a', 'sq', 0, 'w', '160');
      store.setSetValue('a', 'sq', 0, 'r', '3');
      store.programs.add(Program(id: 'old', templateId: 'x', name: 'Old', level: 'x', weeks: 1, start: '2026-12-01', workouts: [
        Workout(id: 'z', week: 1, title: 'Z', date: '2026-12-02', exercises: [squat()]),
      ]));

      final days = store.trainingDays('2026-12-01', '2026-12-31');
      expect(days['2026-12-01']!.volume, 480);
      expect(days['2026-12-01']!.sets, 1);
      expect(days['2026-12-02']!.missed, isTrue);
      expect(days['2026-12-02']!.workouts.length, 1); // the old program's unlogged day is left out
      expect(store.trainingDays('2099-01-01', '2099-01-31')['2099-01-01']!.planned, isTrue);
    });

    test('week summary counts sessions and the heaviest set per lift', () {
      final store = storeWith([
        Workout(id: 'a', week: 1, title: 'A', date: '2026-11-30', exercises: [squat()]),
        Workout(id: 'b', week: 1, title: 'B', date: '2026-12-02', exercises: [squat()]),
      ]);
      store.setSetValue('a', 'sq', 0, 'w', '160');
      store.setSetValue('a', 'sq', 0, 'r', '3');
      store.setSetValue('a', 'sq', 1, 'w', '170');
      store.setSetValue('a', 'sq', 1, 'r', '2');
      final s = store.weekSummary(1);
      expect(s.sessions, 2);
      expect(s.done, 1);
      expect(s.sets, 2);
      expect(s.volume, 820);
      expect(s.top['squat'], (kg: 170.0, reps: '2'));
    });
  });
  group('exercise progress', () {
    // Two programs: an exercise from the library, one typed by hand, and bodyweight work.
    ExerciseSlot row(String id) => ExerciseSlot(id: id, defId: '', name: 'Seal Row ', plan: [PlannedSet(reps: '10'), PlannedSet(reps: '10')]);
    ExerciseSlot dips() => ExerciseSlot(id: 'dp', defId: 'dips', name: 'Dips', plan: [PlannedSet(reps: '10'), PlannedSet(reps: '10')]);

    late AppStore store;
    setUp(() {
      store = storeWith([
        Workout(id: 'a', week: 1, title: 'A', date: '2026-11-02', exercises: [squat(), row('r1'), dips()]),
        Workout(id: 'b', week: 2, title: 'B', date: '2026-11-09', exercises: [squat(), row('r2')]),
        Workout(id: 'c', week: 2, title: 'C', date: '2026-11-11', exercises: [bench()]),
      ]);
      // An older custom program with the same hand-typed exercise.
      store.programs.add(Program(id: 'p0', templateId: 'custom', name: 'Old', level: 'custom', weeks: 1, start: '2026-10-01', workouts: [
        Workout(id: 'o', week: 1, title: 'Old', date: '2026-10-05', exercises: [row('r0')..log.add(LoggedSet(w: '50', r: '10'))]),
      ]));
      void set(String w, String e, int i, String kg, String reps, [String rpe = '']) {
        store.setSetValue(w, e, i, 'w', kg);
        store.setSetValue(w, e, i, 'r', reps);
        if (rpe.isNotEmpty) store.setSetValue(w, e, i, 'rpe', rpe);
      }

      set('a', 'sq', 0, '150', '3', '8');
      set('a', 'sq', 1, '160', '3', '9');
      set('b', 'sq', 0, '165', '3', '8');
      set('b', 'sq', 1, '180', '3');
      store.cycleSetStatus('b', 'sq', 1); // made
      store.cycleSetStatus('b', 'sq', 1); // missed: ignored
      set('a', 'r1', 0, '60', '10');
      set('a', 'r1', 1, '60', '8');
      set('b', 'r2', 0, '65', '10');
      set('a', 'dp', 0, '', '12');
      set('a', 'dp', 1, '', '15');
      // Bench was planned but never logged.
    });

    test('lists logged exercises from every program, most sessions first', () {
      final list = store.loggedExercises();
      expect(list.map((e) => e.key), ['name:seal row', 'squat', 'dips']);
      expect(list.first.sessions, 3);
      expect(list[1].sessions, 2);
    });

    test('hand-typed exercises match by name across programs', () {
      final h = store.exerciseHistory('name:seal row');
      expect(h.map((s) => s.date), ['2026-10-05', '2026-11-02', '2026-11-09']);
      expect(h[1].topKg, 60);
      expect(h[1].topReps, '10');
      expect(h[1].volume, 60 * 10 + 60 * 8);
      expect(h[1].sets, 2);
      expect(h[1].bestReps, 10);
    });

    test('one entry per day with the best estimated max; missed sets ignored', () {
      final h = store.exerciseHistory('squat');
      expect(h.length, 2);
      expect(h[0].topKg, 160);
      expect(h[0].e1rm, greaterThan(170));
      expect(h[1].topKg, 165); // the missed 180 doesn't count
      expect(h[1].sets, 1);
    });

    test('bodyweight work tracks reps without weight', () {
      final h = store.exerciseHistory('dips').single;
      expect(h.topKg, isNull);
      expect(h.e1rm, isNull);
      expect(h.volume, 0);
      expect(h.bestReps, 15);
    });

    test('following an exercise is saved with the data', () {
      store.toggleTracked('dips');
      store.toggleTracked('squat');
      expect(store.toJson()['tracked'], ['dips', 'squat']);
      store.toggleTracked('dips');
      expect(store.trackedExercises, ['squat']);
      store.toggleTracked('squat');
      expect(store.toJson().containsKey('tracked'), isFalse);
    });
  });
}
