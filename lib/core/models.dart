// Data model. Every class round-trips through JSON for local storage and backups.
import 'calc.dart';

// ---------- JSON helpers ----------

double? jd(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
String js(dynamic v) => v == null ? '' : '$v';
int? ji(dynamic v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
List<dynamic> jl(dynamic v) => v is List ? v : const [];
Map<dynamic, dynamic> jm(dynamic v) => v is Map ? v : const {};

int _seq = 0;

/// Short unique id, e.g. "w-lx3k9a1".
String uid([String prefix = 'id']) {
  _seq++;
  return '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_seq.toRadixString(36)}';
}

// ---------- sets ----------

/// A planned set. The load is either a percentage of a competition max (pct, e.g. 0.75)
/// or a fixed weight in kg. Reps is text so it can hold "8 / leg" or "45–60 s".
class PlannedSet {
  double? pct;
  double? kg;
  String reps;
  String rpe;
  String label; // "Top single", "1st attempt", ...

  PlannedSet({this.pct, this.kg, this.reps = '', this.rpe = '', this.label = ''});

  PlannedSet copy() => PlannedSet(pct: pct, kg: kg, reps: reps, rpe: rpe, label: label);

  Map<String, dynamic> toJson() => {
        if (pct != null) 'pct': pct,
        if (kg != null) 'kg': kg,
        'reps': reps,
        if (rpe.isNotEmpty) 'rpe': rpe,
        if (label.isNotEmpty) 'label': label,
      };

  factory PlannedSet.fromJson(Map<dynamic, dynamic> j) => PlannedSet(
        pct: jd(j['pct']),
        kg: jd(j['kg']),
        reps: js(j['reps']),
        rpe: js(j['rpe']),
        label: js(j['label']),
      );
}

/// A logged set. status: 0 = not marked, 1 = good lift (white light), 2 = missed (red light).
class LoggedSet {
  String w;
  String r;
  String rpe;
  int status;

  /// A clip of this set (kept on the phone; optionally shared with the coach).
  SetVideo? video;

  LoggedSet({this.w = '', this.r = '', this.rpe = '', this.status = 0, this.video});

  bool get isEmpty => w.trim().isEmpty && r.trim().isEmpty && rpe.trim().isEmpty && status == 0 && video == null;

  Map<String, dynamic> toJson() =>
      {'w': w, 'r': r, 'rpe': rpe, if (status != 0) 's': status, if (video != null) 'vid': video!.toJson()};

  factory LoggedSet.fromJson(Map<dynamic, dynamic> j) => LoggedSet(
        w: js(j['w']),
        r: js(j['r']),
        rpe: js(j['rpe']),
        status: ji(j['s']) ?? 0,
        video: j['vid'] is Map ? SetVideo.fromJson(j['vid'] as Map) : null,
      );
}

/// A timestamped note on a set video, e.g. "Depth" at 1.84 s.
class VideoMark {
  int ms;
  String label;
  VideoMark({required this.ms, required this.label});

  Map<String, dynamic> toJson() => {'ms': ms, 'l': label};
  factory VideoMark.fromJson(Map<dynamic, dynamic> j) => VideoMark(ms: ji(j['ms']) ?? 0, label: js(j['l']));
}

/// A set's video. [local] is the file on this phone (empty on other devices);
/// [remote] is the path in the private set-videos bucket once shared with a coach.
class SetVideo {
  String id;
  String local;
  String remote;
  int durationMs;
  List<VideoMark> marks;

  SetVideo({required this.id, this.local = '', this.remote = '', this.durationMs = 0, List<VideoMark>? marks})
      : marks = marks ?? [];

  bool get shared => remote.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (local.isNotEmpty) 'local': local,
        if (remote.isNotEmpty) 'remote': remote,
        if (durationMs > 0) 'ms': durationMs,
        if (marks.isNotEmpty) 'marks': [for (final m in marks) m.toJson()],
      };

  factory SetVideo.fromJson(Map<dynamic, dynamic> j) => SetVideo(
        id: js(j['id']).isEmpty ? uid('v') : js(j['id']),
        local: js(j['local']),
        remote: js(j['remote']),
        durationMs: ji(j['ms']) ?? 0,
        marks: [for (final m in jl(j['marks'])) if (m is Map) VideoMark.fromJson(m)],
      );
}

// ---------- exercises ----------

class ExerciseSlot {
  String id; // unique inside its workout; the same id across weeks means "the same slot"
  String defId; // library exercise id
  String name;
  String? lift; // 'squat' | 'bench' | 'deadlift' for the competition lifts (counts toward e1RM)
  String? pctOf; // whose max the percentages use
  bool barbell; // show plate math
  String cue;
  List<PlannedSet> plan;
  List<LoggedSet> log;

  ExerciseSlot({
    required this.id,
    required this.defId,
    required this.name,
    this.lift,
    this.pctOf,
    this.barbell = false,
    this.cue = '',
    List<PlannedSet>? plan,
    List<LoggedSet>? log,
  })  : plan = plan ?? [],
        log = log ?? [];

  double? targetKg(PlannedSet s, Map<String, double> maxes) {
    if (s.pct != null && pctOf != null) {
      final m = maxes[pctOf];
      if (m != null) return r25(m * s.pct!);
    }
    return s.kg;
  }

  bool get hasLog => log.any((x) => !x.isEmpty);

  ExerciseSlot copyPlan() => ExerciseSlot(
        id: id,
        defId: defId,
        name: name,
        lift: lift,
        pctOf: pctOf,
        barbell: barbell,
        cue: cue,
        plan: [for (final s in plan) s.copy()],
      );

  /// "Top single 135 kg @ RPE 8  ·  4 × 3 @ 127.5 kg · RPE 7–8"
  String summary(Map<String, double> maxes) {
    final parts = <String>[];
    var i = 0;
    while (i < plan.length) {
      final t = plan[i];
      final w = targetKg(t, maxes);
      if (t.label.isNotEmpty) {
        parts.add('${t.label}${w == null ? '' : ' ${fmt(w)} kg'}${t.rpe.isNotEmpty ? ' @ RPE ${t.rpe}' : ''}');
        i++;
        continue;
      }
      var n = 1;
      while (i + n < plan.length &&
          plan[i + n].label.isEmpty &&
          targetKg(plan[i + n], maxes) == w &&
          plan[i + n].reps == t.reps &&
          plan[i + n].rpe == t.rpe) {
        n++;
      }
      parts.add('$n × ${t.reps}${w == null ? '' : ' @ ${fmt(w)} kg'}${t.rpe.isNotEmpty ? ' · RPE ${t.rpe}' : ''}');
      i += n;
    }
    return parts.isEmpty ? 'No sets planned' : parts.join('  ·  ');
  }

  Map<String, dynamic> toJson() {
    final rows = [for (final x in log) x.toJson()];
    while (rows.isNotEmpty && LoggedSet.fromJson(rows.last).isEmpty) {
      rows.removeLast();
    }
    return {
      'id': id,
      'def': defId,
      'name': name,
      if (lift != null) 'lift': lift,
      if (pctOf != null) 'pctOf': pctOf,
      if (barbell) 'bar': true,
      if (cue.isNotEmpty) 'cue': cue,
      'plan': [for (final s in plan) s.toJson()],
      if (rows.isNotEmpty) 'log': rows,
    };
  }

  factory ExerciseSlot.fromJson(Map<dynamic, dynamic> j) => ExerciseSlot(
        id: js(j['id']),
        defId: js(j['def']),
        name: js(j['name']),
        lift: j['lift'] == null ? null : js(j['lift']),
        pctOf: j['pctOf'] == null ? null : js(j['pctOf']),
        barbell: j['bar'] == true,
        cue: js(j['cue']),
        plan: [for (final s in jl(j['plan'])) PlannedSet.fromJson(jm(s))],
        log: [for (final s in jl(j['log'])) LoggedSet.fromJson(jm(s))],
      );
}

/// An exercise in the library (built-in or created by the lifter).
class ExerciseDef {
  final String id;
  final String name;
  final String category;
  final bool barbell;
  final String? pctOf;
  final String? lift;
  final bool custom;

  const ExerciseDef(this.id, this.name, this.category,
      {this.barbell = false, this.pctOf, this.lift, this.custom = false});

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        if (barbell) 'bar': true,
        if (pctOf != null) 'pctOf': pctOf,
      };

  factory ExerciseDef.fromJson(Map<dynamic, dynamic> j) => ExerciseDef(
        js(j['id']),
        js(j['name']),
        js(j['category']).isEmpty ? 'Other' : js(j['category']),
        barbell: j['bar'] == true,
        pctOf: j['pctOf'] == null ? null : js(j['pctOf']),
        custom: true,
      );
}

// ---------- workouts and programs ----------

class Workout {
  String id;
  int week;
  String title;
  String timeHint;
  String date; // ISO, editable
  String note; // coach note from the program
  List<ExerciseSlot> exercises;

  // what the lifter logs
  int? durationMin;
  String? startedAt; // ISO date-time while the workout is running
  bool completed;
  double? bodyweight;
  String notes;
  Readiness? readiness;
  double loadScale; // 1.0 = as planned, 0.95 = 5% lighter today

  Workout({
    required this.id,
    required this.week,
    required this.title,
    required this.date,
    this.timeHint = '',
    this.note = '',
    List<ExerciseSlot>? exercises,
    this.durationMin,
    this.startedAt,
    this.completed = false,
    this.bodyweight,
    this.notes = '',
    this.readiness,
    this.loadScale = 1.0,
  }) : exercises = exercises ?? [];

  bool get isLive => startedAt != null && !completed;

  int? get elapsedMin {
    final s = startedAt == null ? null : DateTime.tryParse(startedAt!);
    if (s == null) return null;
    return DateTime.now().difference(s).inMinutes;
  }

  bool get hasLog =>
      completed ||
      startedAt != null ||
      durationMin != null ||
      bodyweight != null ||
      notes.trim().isNotEmpty ||
      exercises.any((e) => e.hasLog);

  Workout copyPlan({required String id, required int week, required String date}) => Workout(
        id: id,
        week: week,
        title: title,
        timeHint: timeHint,
        date: date,
        note: note,
        exercises: [for (final e in exercises) e.copyPlan()],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'week': week,
        'title': title,
        if (timeHint.isNotEmpty) 'time': timeHint,
        'date': date,
        if (note.isNotEmpty) 'note': note,
        'ex': [for (final e in exercises) e.toJson()],
        if (durationMin != null) 'dur': durationMin,
        if (startedAt != null) 'started': startedAt,
        if (completed) 'done': true,
        if (bodyweight != null) 'bw': bodyweight,
        if (notes.isNotEmpty) 'notes': notes,
        if (readiness != null) 'ready': readiness!.toJson(),
        if (loadScale != 1.0) 'scale': loadScale,
      };

  factory Workout.fromJson(Map<dynamic, dynamic> j) => Workout(
        id: js(j['id']),
        week: ji(j['week']) ?? 1,
        title: js(j['title']),
        timeHint: js(j['time']),
        date: js(j['date']),
        note: js(j['note']),
        exercises: [for (final e in jl(j['ex'])) ExerciseSlot.fromJson(jm(e))],
        durationMin: ji(j['dur']),
        startedAt: j['started'] == null ? null : js(j['started']),
        completed: j['done'] == true,
        bodyweight: jd(j['bw']),
        notes: js(j['notes']),
        readiness: j['ready'] is Map ? Readiness.fromJson(jm(j['ready'])) : null,
        loadScale: jd(j['scale']) ?? 1.0,
      );
}

/// How ready the lifter felt before a workout. Energy, soreness and stress are 1–5.
class Readiness {
  double sleepHours;
  int energy; // 1 = drained, 5 = great
  int soreness; // 1 = none, 5 = very sore
  int stress; // 1 = calm, 5 = very stressed

  Readiness({this.sleepHours = 7, this.energy = 3, this.soreness = 2, this.stress = 2});

  /// 0–100. Sleep counts most, then energy, soreness and stress.
  int get score {
    double c(double v) => v.clamp(0.0, 1.0).toDouble();
    final s = c((sleepHours - 4) / 4);
    final e = c((energy - 1) / 4);
    final so = c((5 - soreness) / 4);
    final st = c((5 - stress) / 4);
    return (100 * (0.35 * s + 0.30 * e + 0.20 * so + 0.15 * st)).round();
  }

  /// Suggested load for today's main lifts.
  double get suggestedScale => score < 35 ? 0.90 : (score < 50 ? 0.95 : 1.0);

  String get advice {
    final v = score;
    if (v >= 70) return 'Good to go. Train as planned.';
    if (v >= 50) return 'Moderate. Keep the main lift as planned and drop a back-off set if bar speed slows.';
    if (v >= 35) return 'Low. Take the main lifts about 5% lighter today and keep the technique sharp.';
    return 'Very low. Go about 10% lighter, or make today a technique session.';
  }

  Map<String, dynamic> toJson() =>
      {'sleep': sleepHours, 'energy': energy, 'soreness': soreness, 'stress': stress, 'score': score};

  factory Readiness.fromJson(Map<dynamic, dynamic> j) => Readiness(
        sleepHours: jd(j['sleep']) ?? 7,
        energy: ji(j['energy']) ?? 3,
        soreness: ji(j['soreness']) ?? 2,
        stress: ji(j['stress']) ?? 2,
      );
}

/// A change to a competition max for the rest of a program, from RPE feedback.
class Adjustment {
  String id;
  String lift;
  int fromWeek;
  double kg;
  String reason;
  String sourceWorkoutId;

  Adjustment({
    required this.id,
    required this.lift,
    required this.fromWeek,
    required this.kg,
    required this.reason,
    required this.sourceWorkoutId,
  });

  Map<String, dynamic> toJson() =>
      {'id': id, 'lift': lift, 'from': fromWeek, 'kg': kg, 'reason': reason, 'src': sourceWorkoutId};

  factory Adjustment.fromJson(Map<dynamic, dynamic> j) => Adjustment(
        id: js(j['id']),
        lift: js(j['lift']),
        fromWeek: ji(j['from']) ?? 1,
        kg: jd(j['kg']) ?? 0,
        reason: js(j['reason']),
        sourceWorkoutId: js(j['src']),
      );
}

class Program {
  String id;
  String templateId;
  String name;
  String level;
  int weeks;
  List<String> weekLabels;
  String start; // ISO date of day 1
  List<Workout> workouts;
  List<Adjustment> adjustments;

  Program({
    required this.id,
    required this.templateId,
    required this.name,
    required this.level,
    required this.weeks,
    required this.start,
    List<String>? weekLabels,
    List<Workout>? workouts,
    List<Adjustment>? adjustments,
  })  : weekLabels = weekLabels ?? [],
        workouts = workouts ?? [],
        adjustments = adjustments ?? [];

  String weekLabel(int w) => (w - 1 < weekLabels.length) ? weekLabels[w - 1] : '';

  Map<String, dynamic> toJson() => {
        'id': id,
        'template': templateId,
        'name': name,
        'level': level,
        'weeks': weeks,
        'labels': weekLabels,
        'start': start,
        'workouts': [for (final w in workouts) w.toJson()],
        if (adjustments.isNotEmpty) 'adj': [for (final a in adjustments) a.toJson()],
      };

  factory Program.fromJson(Map<dynamic, dynamic> j) => Program(
        id: js(j['id']),
        templateId: js(j['template']),
        name: js(j['name']),
        level: js(j['level']),
        weeks: ji(j['weeks']) ?? 8,
        start: js(j['start']),
        weekLabels: [for (final s in jl(j['labels'])) js(s)],
        workouts: [for (final w in jl(j['workouts'])) Workout.fromJson(jm(w))],
        adjustments: [for (final a in jl(j['adj'])) Adjustment.fromJson(jm(a))],
      );
}

// ---------- athlete ----------

class Profile {
  String name;
  String sex; // 'male' | 'female'
  double heightCm;
  String division; // 'classic' | 'equipped'
  String weightClass; // e.g. '105', '120+', '82.5'
  String federation; // 'ipf' | 'usapl' | 'uspa' | 'wrpf' (see kFederations)
  String score; // '' = the federation's own formula, or 'gl' | 'dots' | 'wilks' | 'wilks2020'
  Map<String, double> maxes;
  Map<String, List<double>> goals; // [target, stretch]
  List<double> bwTarget; // meet weight range [low, high]

  Profile({
    required this.name,
    required this.sex,
    required this.heightCm,
    required this.division,
    required this.weightClass,
    this.federation = 'ipf',
    this.score = '',
    required this.maxes,
    required this.goals,
    required this.bwTarget,
  });

  bool get female => sex == 'female';
  bool get equipped => division == 'equipped';
  double? get classLimit => weightClass.endsWith('+') ? null : double.tryParse(weightClass);
  Federation get fed => federationById(federation);
  List<String> get classes => fed.classes(female);

  /// The formula used for "points" across the app.
  String get scoreFormula => kScoreFormulas.contains(score) ? score : fed.score;

  factory Profile.defaults() => Profile(
        name: '',
        sex: 'male',
        heightCm: 185,
        division: 'classic',
        weightClass: '105',
        maxes: {'squat': 150, 'bench': 130, 'deadlift': 200},
        goals: {
          'squat': [165, 170],
          'bench': [132.5, 135],
          'deadlift': [210, 215],
        },
        bwTarget: [100, 103],
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'sex': sex,
        'height': heightCm,
        'division': division,
        'class': weightClass,
        'fed': federation,
        if (score.isNotEmpty) 'score': score,
        'maxes': maxes,
        'goals': goals,
        'bwTarget': bwTarget,
      };

  factory Profile.fromJson(Map<dynamic, dynamic> j) {
    final d = Profile.defaults();
    final maxes = {...d.maxes};
    jm(j['maxes']).forEach((k, v) {
      final n = jd(v);
      if (n != null) maxes['$k'] = n;
    });
    final goals = {...d.goals};
    jm(j['goals']).forEach((k, v) {
      final l = [for (final x in jl(v)) jd(x) ?? 0.0];
      if (l.length == 2) goals['$k'] = l;
    });
    final bw = [for (final x in jl(j['bwTarget'])) jd(x) ?? 0.0];
    return Profile(
      name: js(j['name']),
      sex: js(j['sex']) == 'female' ? 'female' : 'male',
      heightCm: jd(j['height']) ?? d.heightCm,
      division: js(j['division']) == 'equipped' ? 'equipped' : 'classic',
      weightClass: js(j['class']).isEmpty ? d.weightClass : js(j['class']),
      federation: kFederations.any((f) => f.id == js(j['fed'])) ? js(j['fed']) : 'ipf',
      score: kScoreFormulas.contains(js(j['score'])) ? js(j['score']) : '',
      maxes: maxes,
      goals: goals,
      bwTarget: bw.length == 2 ? bw : d.bwTarget,
    );
  }
}

/// One day's body measurements. A quick weigh-in fills only weight;
/// an InBody-style scan fills the rest.
class BodyEntry {
  String date;
  double? weight; // kg
  double? smm; // skeletal muscle mass, kg
  double? fatMass; // body fat mass, kg
  double? pbf; // percent body fat
  double? water; // total body water, L
  double? visceral; // visceral fat level
  double? bmr; // basal metabolic rate, kcal
  double? score; // InBody score
  double? waist; // cm
  String note;

  BodyEntry({
    required this.date,
    this.weight,
    this.smm,
    this.fatMass,
    this.pbf,
    this.water,
    this.visceral,
    this.bmr,
    this.score,
    this.waist,
    this.note = '',
  });

  double? get bodyFatPct {
    if (pbf != null) return pbf;
    if (weight != null && fatMass != null && weight! > 0) return fatMass! / weight! * 100;
    return null;
  }

  double? get leanMass => (weight != null && fatMass != null) ? weight! - fatMass! : null;

  double? bmi(double heightCm) {
    if (weight == null || heightCm <= 0) return null;
    final m = heightCm / 100;
    return weight! / (m * m);
  }

  bool get isEmpty => [weight, smm, fatMass, pbf, water, visceral, bmr, score, waist].every((v) => v == null);

  Map<String, dynamic> toJson() => {
        'date': date,
        if (weight != null) 'weight': weight,
        if (smm != null) 'smm': smm,
        if (fatMass != null) 'fat': fatMass,
        if (pbf != null) 'pbf': pbf,
        if (water != null) 'water': water,
        if (visceral != null) 'visceral': visceral,
        if (bmr != null) 'bmr': bmr,
        if (score != null) 'score': score,
        if (waist != null) 'waist': waist,
        if (note.isNotEmpty) 'note': note,
      };

  factory BodyEntry.fromJson(Map<dynamic, dynamic> j) => BodyEntry(
        date: js(j['date']),
        weight: jd(j['weight']),
        smm: jd(j['smm']),
        fatMass: jd(j['fat']),
        pbf: jd(j['pbf']),
        water: jd(j['water']),
        visceral: jd(j['visceral']),
        bmr: jd(j['bmr']),
        score: jd(j['score']),
        waist: jd(j['waist']),
        note: js(j['note']),
      );
}

class CheckIn {
  String sleep;
  String pain;
  String notes;
  CheckIn({this.sleep = '', this.pain = '', this.notes = ''});
  Map<String, dynamic> toJson() => {'sleep': sleep, 'pain': pain, 'notes': notes};
  factory CheckIn.fromJson(Map<dynamic, dynamic> j) =>
      CheckIn(sleep: js(j['sleep']), pain: js(j['pain']), notes: js(j['notes']));
}

/// Gym setup: bar, available plates, collars and rest timer defaults.
class GymPrefs {
  double bar;
  List<double> plates;
  bool collars; // competition collars, 2.5 kg each
  int restMain; // seconds, competition lifts and their variations
  int restAccessory; // seconds
  bool autoRest; // start the rest timer when a set gets a white light

  GymPrefs({
    this.bar = 20,
    List<double>? plates,
    this.collars = false,
    this.restMain = 180,
    this.restAccessory = 90,
    this.autoRest = true,
  }) : plates = plates ?? [25, 20, 15, 10, 5, 2.5, 1.25];

  double get collarKg => collars ? 5 : 0;

  Map<String, dynamic> toJson() => {
        'bar': bar,
        'plates': plates,
        'collars': collars,
        'restMain': restMain,
        'restAcc': restAccessory,
        'autoRest': autoRest,
      };

  factory GymPrefs.fromJson(Map<dynamic, dynamic> j) {
    final plates = [for (final x in jl(j['plates'])) jd(x)].whereType<double>().toList();
    return GymPrefs(
      bar: jd(j['bar']) ?? 20,
      plates: plates.isEmpty ? null : plates,
      collars: j['collars'] == true,
      restMain: ji(j['restMain']) ?? 180,
      restAccessory: ji(j['restAcc']) ?? 90,
      autoRest: j['autoRest'] != false,
    );
  }
}

/// Which reminders this phone shows. Off until the lifter turns them on,
/// because Android asks for permission the first time.
class NotifyPrefs {
  bool workouts; // "Squat day today" on training days
  bool meet; // countdown: 7 days, weigh-in in 3 days, tomorrow, meet day
  bool rest; // "Rest over" when the app is in the background
  int minuteOfDay; // when workout and meet reminders arrive, e.g. 8:00 = 480

  NotifyPrefs({this.workouts = false, this.meet = false, this.rest = false, this.minuteOfDay = 8 * 60});

  bool get any => workouts || meet || rest;

  Map<String, dynamic> toJson() => {'workouts': workouts, 'meet': meet, 'rest': rest, 'at': minuteOfDay};

  factory NotifyPrefs.fromJson(Map<dynamic, dynamic> j) => NotifyPrefs(
        workouts: j['workouts'] == true,
        meet: j['meet'] == true,
        rest: j['rest'] == true,
        minuteOfDay: (ji(j['at']) ?? 8 * 60).clamp(0, 24 * 60 - 1).toInt(),
      );
}

// ---------- competition ----------

/// One attempt on the platform: the weight and the three referee lights
/// (0 = not judged yet, 1 = white / good lift, 2 = red / no lift).
class Attempt {
  String kg;
  List<int> lights;

  Attempt({this.kg = '', List<int>? lights}) : lights = lights ?? [0, 0, 0];

  bool get judged => lights.every((l) => l != 0);
  bool get good => lights.where((l) => l == 1).length >= 2;
  bool get decided => lights.where((l) => l == 1).length >= 2 || lights.where((l) => l == 2).length >= 2;

  Map<String, dynamic> toJson() => {'kg': kg, 'lights': lights};

  factory Attempt.fromJson(Map<dynamic, dynamic> j) {
    final l = [for (final x in jl(j['lights'])) ji(x) ?? 0];
    return Attempt(kg: js(j['kg']), lights: l.length == 3 ? l : null);
  }
}

class Meet {
  String id;
  String name;
  String date; // ISO
  String federation;
  String weighIn; // '2h' | '24h'
  String location;
  Map<String, List<Attempt>> attempts; // lift -> 3 attempts (planned, then results)
  double? weighInKg;
  Set<String> checklist; // ticked items
  String notes;

  Meet({
    required this.id,
    required this.name,
    required this.date,
    this.federation = 'IPF',
    this.weighIn = '2h',
    this.location = '',
    Map<String, List<Attempt>>? attempts,
    this.weighInKg,
    Set<String>? checklist,
    this.notes = '',
  })  : attempts = attempts ?? {for (final l in kLifts) l: [Attempt(), Attempt(), Attempt()]},
        checklist = checklist ?? {};

  /// Best good lift for one lift, or null.
  double? best(String lift) {
    double? b;
    for (final a in attempts[lift] ?? const <Attempt>[]) {
      final v = parseNum(a.kg);
      if (a.good && v != null && (b == null || v > b)) b = v;
    }
    return b;
  }

  /// Meet total: only counts when every lift has a good attempt.
  double? get total {
    final v = [for (final l in kLifts) best(l)];
    if (v.any((x) => x == null)) return null;
    return v.fold<double>(0, (a, x) => a + x!);
  }

  /// Planned total from the 3rd attempts (or the last planned weight).
  double? plannedTotal(int attempt) {
    var sum = 0.0;
    for (final l in kLifts) {
      final v = parseNum((attempts[l] ?? const <Attempt>[]).length > attempt ? attempts[l]![attempt].kg : '');
      if (v == null) return null;
      sum += v;
    }
    return sum;
  }

  bool get started => attempts.values.any((list) => list.any((a) => a.lights.any((l) => l != 0)));

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'date': date,
        'federation': federation,
        'weighIn': weighIn,
        if (location.isNotEmpty) 'location': location,
        'attempts': {for (final e in attempts.entries) e.key: [for (final a in e.value) a.toJson()]},
        if (weighInKg != null) 'weighInKg': weighInKg,
        'checklist': checklist.toList(),
        if (notes.isNotEmpty) 'notes': notes,
      };

  factory Meet.fromJson(Map<dynamic, dynamic> j) {
    final att = <String, List<Attempt>>{};
    for (final l in kLifts) {
      final list = [for (final a in jl(jm(j['attempts'])[l])) Attempt.fromJson(jm(a))];
      while (list.length < 3) {
        list.add(Attempt());
      }
      att[l] = list.take(3).toList();
    }
    return Meet(
      id: js(j['id']),
      name: js(j['name']),
      date: js(j['date']),
      federation: js(j['federation']).isEmpty ? 'IPF' : js(j['federation']),
      weighIn: js(j['weighIn']) == '24h' ? '24h' : '2h',
      location: js(j['location']),
      attempts: att,
      weighInKg: jd(j['weighInKg']),
      checklist: {for (final x in jl(j['checklist'])) js(x)},
      notes: js(j['notes']),
    );
  }
}

/// Percentile cut points (p1..p99) from real competition results.
class Percentiles {
  final String sex; // 'male' | 'female'
  final String equipment; // 'classic' | 'equipped'
  final String weightClass; // '105', '120+', or 'all'
  final String metric; // 'total' | 'gl' | 'squat' | 'bench' | 'deadlift'
  final int n;
  final List<double> cuts;
  final String source;

  const Percentiles(this.sex, this.equipment, this.weightClass, this.metric, this.n, this.cuts, this.source);

  Map<String, dynamic> toJson() => {
        'sex': sex,
        'equipment': equipment,
        'weight_class': weightClass,
        'metric': metric,
        'n': n,
        'p': cuts,
        'source': source,
      };

  factory Percentiles.fromJson(Map<dynamic, dynamic> j) => Percentiles(
        js(j['sex']),
        js(j['equipment']),
        js(j['weight_class']),
        js(j['metric']),
        ji(j['n']) ?? 0,
        [for (final x in jl(j['p'])) jd(x) ?? 0],
        js(j['source']),
      );
}

// ---------- coach mode (rows from the cloud) ----------

/// A link between a coach and an athlete (v_coach_links).
class CoachLink {
  final String id;
  final String coachId;
  final String athleteId;
  final String coachName;
  final String athleteName;
  final String athleteSex;
  final String athleteDivision;
  final String athleteClass;
  final DateTime? athleteSyncedAt;
  final DateTime? since;

  CoachLink({
    required this.id,
    required this.coachId,
    required this.athleteId,
    this.coachName = '',
    this.athleteName = '',
    this.athleteSex = 'male',
    this.athleteDivision = 'classic',
    this.athleteClass = '',
    this.athleteSyncedAt,
    this.since,
  });

  factory CoachLink.fromJson(Map<dynamic, dynamic> j) => CoachLink(
        id: js(j['id']),
        coachId: js(j['coach_id']),
        athleteId: js(j['athlete_id']),
        coachName: js(j['coach_name']),
        athleteName: js(j['athlete_name']),
        athleteSex: js(j['athlete_sex']).isEmpty ? 'male' : js(j['athlete_sex']),
        athleteDivision: js(j['athlete_division']).isEmpty ? 'classic' : js(j['athlete_division']),
        athleteClass: js(j['athlete_class']),
        athleteSyncedAt: DateTime.tryParse(js(j['athlete_synced_at']))?.toLocal(),
        since: DateTime.tryParse(js(j['created_at']))?.toLocal(),
      );
}

/// A comment on one of an athlete's workouts, by the athlete or their coach.
class CoachComment {
  final String id;
  final String athleteId;
  final String authorId;
  final String programId;
  final String workoutId;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;

  CoachComment({
    required this.id,
    required this.athleteId,
    required this.authorId,
    required this.programId,
    required this.workoutId,
    required this.body,
    required this.createdAt,
    this.readAt,
  });

  factory CoachComment.fromJson(Map<dynamic, dynamic> j) => CoachComment(
        id: js(j['id']),
        athleteId: js(j['athlete_id']),
        authorId: js(j['author_id']),
        programId: js(j['program_id']),
        workoutId: js(j['workout_id']),
        body: js(j['body']),
        createdAt: DateTime.tryParse(js(j['created_at']))?.toLocal() ?? DateTime.now(),
        readAt: DateTime.tryParse(js(j['read_at']))?.toLocal(),
      );
}

/// A program a coach sent to an athlete. status: 'sent', 'accepted' or 'declined'.
class ProgramAssignment {
  final String id;
  final String coachId;
  final String athleteId;
  final Map<String, dynamic> program;
  final String note;
  final String status;
  final DateTime? createdAt;

  ProgramAssignment({
    required this.id,
    required this.coachId,
    required this.athleteId,
    required this.program,
    this.note = '',
    this.status = 'sent',
    this.createdAt,
  });

  String get programName => js(program['name']);
  int get weeks => ji(program['weeks']) ?? 0;
  String get start => js(program['start']);

  factory ProgramAssignment.fromJson(Map<dynamic, dynamic> j) => ProgramAssignment(
        id: js(j['id']),
        coachId: js(j['coach_id']),
        athleteId: js(j['athlete_id']),
        program: Map<String, dynamic>.from(jm(j['program'])),
        note: js(j['note']),
        status: js(j['status']).isEmpty ? 'sent' : js(j['status']),
        createdAt: DateTime.tryParse(js(j['created_at']))?.toLocal(),
      );
}
