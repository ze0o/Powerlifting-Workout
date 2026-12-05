// Progress tab: estimated total with IPF GL points, then one card per lift.
import 'package:flutter/material.dart';

import '../../core/calc.dart';
import '../../core/library.dart';
import '../../core/models.dart';
import '../../core/store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../motion.dart';
import 'prediction_card.dart';
import 'share_cards.dart';
import 'tools_screen.dart';
import 'workout_screen.dart';
import '../../l10n/l10n.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final prog = store.active;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ScreenHeader(
          eyebrow: prog == null ? 'NO PROGRAM' : prog.name.toUpperCase(),
          title: 'PROGRESS',
          actions: [
            IconButton(
              tooltip: 'Plate and GL calculators',
              icon: Icon(Icons.calculate_outlined, color: Palette.of(context).onNavy),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ToolsScreen())),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            children: [
              const TotalCard(),
              const SizedBox(height: 12),
              const PredictionCard(),
              const SizedBox(height: 12),
              const TrainingCalendarCard(),
              const SizedBox(height: 12),
              const WeekLoadCard(),
              const SizedBox(height: 12),
              const RecordsCard(),
              const SizedBox(height: 12),
              const ExerciseProgressSection(),
              for (final l in kLifts) ...[LiftCard(lift: l), const SizedBox(height: 12)],
              Text(
                'Estimated maxes come from the competition lifts you log (squat, bench, deadlift), '
                'counting RPE as reps left in the tank. Missed sets are ignored.',
                style: TextStyle(color: Palette.of(context).muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class TotalCard extends StatelessWidget {
  const TotalCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final pr = store.profile;
    final best = {for (final l in kLifts) l: store.bestOverall(l)};
    final complete = best.values.every((v) => v != null);
    final total = complete ? kLifts.map((l) => r25(best[l]!)).reduce((a, b) => a + b) : null;
    final startTotal = kLifts.map((l) => pr.maxes[l] ?? 0.0).reduce((a, b) => a + b);
    final goalTotal = kLifts.map((l) => pr.goals[l]?[0] ?? 0.0).reduce((a, b) => a + b);
    final bw = store.latestWeight;
    final meetBw = (pr.bwTarget[0] + pr.bwTarget[1]) / 2;
    // Points with the lifter's federation formula (GL for the IPF, DOTS for USAPL, ...).
    final glNow = total == null ? null : store.points(total, bw);
    final glStart = store.points(startTotal, bw ?? meetBw);
    final glGoal = store.points(goalTotal, meetBw);
    final short = tr(context, kScoreNames[pr.scoreFormula]!);
    final cls = pr.weightClass.endsWith('+') ? pr.weightClass : '−${pr.weightClass}';
    final division = '${pr.equipped ? 'EQUIPPED' : 'CLASSIC'} · ${pr.female ? 'WOMEN' : 'MEN'} $cls';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: p.navy, borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ESTIMATED TOTAL · $division', style: eyebrowStyle(context, color: p.navyMuted)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUpText(total,
                  style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, height: 1, color: p.onNavy, fontFeatures: kTabular)),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: T('kg', style: TextStyle(color: p.navyMuted, fontWeight: FontWeight.w700)),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  T(store.pointsName.toUpperCase(), style: eyebrowStyle(context, color: p.navyMuted)),
                  CountUpText(glNow,
                      format: (v) => v.toStringAsFixed(1),
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: p.onNavy, fontFeatures: kTabular)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: [
            for (final l in kLifts)
              Expanded(
                child: Row(children: [
                  Container(width: 4, height: 28, color: p.lift(l)),
                  const SizedBox(width: 6),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kLiftNames[l]!.toUpperCase(), style: eyebrowStyle(context, color: p.navyMuted)),
                    Text(best[l] == null ? '—' : fmt(r25(best[l]!)),
                        style: TextStyle(fontWeight: FontWeight.w800, color: p.onNavy, fontFeatures: kTabular)),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 12),
          Container(height: 1, color: Colors.white.withAlpha(30)),
          const SizedBox(height: 10),
          Text(
            'Start ${fmt(startTotal)} kg${glStart == null ? '' : ' (${glStart.toStringAsFixed(1)} $short)'}  ·  '
            'Goal ${fmt(goalTotal)} kg${glGoal == null ? '' : ' (${glGoal.toStringAsFixed(1)} $short at ${fmt1(meetBw)} kg)'}',
            style: TextStyle(color: p.navyMuted, fontSize: 12.5, fontFeatures: kTabular),
          ),
          if (bw == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: T('Log your bodyweight to see live points.', style: TextStyle(color: p.navyMuted, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

class LiftCard extends StatelessWidget {
  final String lift;
  const LiftCard({super.key, required this.lift});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final weeks = store.active?.weeks ?? 8;
    final best = store.bestByWeek(lift);
    final m = store.profile.maxes[lift] ?? 0.0;
    final g = store.profile.goals[lift] ?? [m, m];
    final top = best.isEmpty ? null : best.values.reduce((a, b) => a > b ? a : b);
    double pct(double x) => g[1] - m == 0 ? 0 : ((x - m) / (g[1] - m)).clamp(0.0, 1.0).toDouble();
    final pts = (best.keys.toList()..sort()).map((w) => ChartPoint(w.toDouble(), best[w]!)).toList();
    final (lo, hi, step) = niceRange([m, g[1], ...pts.map((e) => e.y)], 5);
    final color = p.lift(lift);
    final everyOther = weeks > 10;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LiftTag(lift),
                  const SizedBox(height: 6),
                  T('BEST ESTIMATED MAX', style: eyebrowStyle(context)),
                ]),
              ),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: top == null ? '—' : fmt(r25(top)),
                    style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, height: 1)),
                TextSpan(text: ' kg', style: TextStyle(fontSize: 14, color: p.muted, fontWeight: FontWeight.w600)),
              ]), style: const TextStyle(fontFeatures: kTabular)),
            ],
          ),
          if (!store.readOnly && top != null && r25(top) >= m + 2.5) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              decoration: BoxDecoration(
                color: p.ok.withAlpha(24),
                border: Border.all(color: p.ok.withAlpha(120)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                Icon(Icons.trending_up, color: p.ok, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Your estimated max is ${fmt(r25(top))} kg, above your ${fmt(m)} kg max.',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                TextButton(
                  onPressed: () async {
                    final ok = await confirmDialog(context,
                        title: 'Update your ${kLiftNames[lift]!.toLowerCase()} max to ${fmt(r25(top))} kg?',
                        body: 'Every % target for this lift goes up. RPE adjustments for it are cleared, '
                            'because the new max already includes them.',
                        action: 'Update max');
                    if (ok) store.updateMax(lift, r25(top));
                  },
                  child: const T('Update'),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 14, children: [
            _fact(context, 'Start', m),
            _fact(context, 'Target', g[0]),
            _fact(context, 'Stretch', g[1]),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, c) {
            return SizedBox(
              height: 14,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 3,
                  child: Container(height: 8, decoration: BoxDecoration(color: p.sunk, borderRadius: BorderRadius.circular(4))),
                ),
                Positioned(
                  left: 0,
                  top: 3,
                  child: Container(
                    width: c.maxWidth * (top == null ? 0 : pct(top)),
                    height: 8,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                Positioned(left: c.maxWidth * pct(g[0]) - 1, top: 0, child: Container(width: 2, height: 14, color: p.ink)),
              ]),
            );
          }),
          const SizedBox(height: 10),
          LineChart(
            points: pts,
            xMin: 1,
            xMax: weeks.toDouble(),
            yMin: lo,
            yMax: hi,
            yStep: step,
            xLabels: [for (var i = 1; i <= weeks; i++) (!everyOther || i.isOdd) ? 'W$i' : ''],
            color: color,
            guides: [
              GuideLine(m, 'start', p.muted),
              GuideLine(g[1], fmt(g[1]), color.withAlpha(190)),
            ],
            emptyText: 'Log a ${kLiftNames[lift]!.toLowerCase()} session to start the line',
          ),
        ],
      ),
    );
  }

  Widget _fact(BuildContext context, String label, double v) {
    final p = Palette.of(context);
    return Text.rich(
        TextSpan(children: [
          TextSpan(text: '$label '),
          TextSpan(text: fmt(v), style: TextStyle(color: p.ink, fontWeight: FontWeight.w800)),
        ]),
        style: TextStyle(fontSize: 13, color: p.muted, fontFeatures: kTabular));
  }
}

/// Personal records across every program: best 1, 3 and 5 rep weights and best estimated max.
class RecordsCard extends StatelessWidget {
  const RecordsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    const cols = ['1RM', '3RM', '5RM', 'e1RM'];
    final data = {for (final l in kLifts) l: store.personalRecords(l)};
    final any = data.values.any((m) => m.values.any((v) => v != null));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: T('PERSONAL RECORDS', style: headingStyle(context, size: 18))),
            if (any)
              IconButton(
                tooltip: tr(context, 'Share your records'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.ios_share, size: 20),
                onPressed: () => shareRecords(context),
              ),
          ]),
          const SizedBox(height: 2),
          T('Heaviest weight for at least 1, 3 and 5 reps, from every program you have logged. Tap a record to share it.',
              style: TextStyle(color: p.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          Row(children: [
            const SizedBox(width: 74),
            for (final c in cols) Expanded(child: Text(c, textAlign: TextAlign.center, style: eyebrowStyle(context))),
          ]),
          const SizedBox(height: 6),
          for (final l in kLifts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(width: 74, child: Align(alignment: Alignment.centerLeft, child: LiftTag(l))),
                for (final c in cols)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: data[l]![c] == null ? null : () => sharePr(context, l, c, data[l]![c]!),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(children: [
                          Text(
                            data[l]![c] == null ? '—' : fmt(c == 'e1RM' ? r25(data[l]![c]!.kg) : data[l]![c]!.kg),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, fontFeatures: kTabular),
                          ),
                          if (data[l]![c] != null)
                            Text(shortDate(data[l]![c]!.date), style: TextStyle(fontSize: 10.5, color: p.muted)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          if (!any)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: T('Log squat, bench or deadlift sets and your records appear here.',
                  style: TextStyle(color: p.muted, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

/// Month view: one square per day, darker for more volume lifted.
/// Red outline = a planned workout that was missed, grey outline = coming up.
class TrainingCalendarCard extends StatefulWidget {
  const TrainingCalendarCard({super.key});

  @override
  State<TrainingCalendarCard> createState() => _TrainingCalendarCardState();
}

class _TrainingCalendarCardState extends State<TrainingCalendarCard> {
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  static const _weekdaysAr = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
  static const _weekdaysEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  void _shift(int months) => setState(() => month = DateTime(month.year, month.month + months));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final first = isoDate(month);
    final daysIn = DateTime(month.year, month.month + 1, 0).day;
    final last = isoDate(DateTime(month.year, month.month, daysIn));
    final days = store.trainingDays(first, last);
    final trained = days.values.where((d) => d.sets > 0).toList();
    final maxVol = trained.fold<double>(0, (a, d) => d.volume > a ? d.volume : a);
    final totalVol = trained.fold<double>(0, (a, d) => a + d.volume);
    final missed = days.values.where((d) => d.missed).length;
    final lead = month.weekday - 1; // Monday first
    final today = todayIso();
    final heat = p.navy == Palette.dark.navy ? p.blue : p.navy;
    final thisMonth = month.year == DateTime.now().year && month.month == DateTime.now().month;

    // 0 = rest day, 1..4 = share of the month's biggest day.
    int level(TrainingDay? d) {
      if (d == null || d.sets == 0) return 0;
      if (maxVol <= 0) return 1;
      final f = d.volume / maxVol;
      return f > .75 ? 4 : (f > .5 ? 3 : (f > .25 ? 2 : 1));
    }

    Widget cell(int day) {
      final iso = isoDate(DateTime(month.year, month.month, day));
      final d = days[iso];
      final lv = level(d);
      final fill = lv == 0 ? p.sunk : heat.withAlpha(const [0, 70, 120, 185, 255][lv]);
      final border = d == null
          ? null
          : (d.missed && lv == 0
              ? Border.all(color: p.red, width: 1.5)
              : (d.planned && lv == 0 ? Border.all(color: p.muted, width: 1.2) : null));
      return Tooltip(
        message: d == null
            ? shortDate(iso)
            : '${shortDate(iso)} · ${d.sets > 0 ? tr(context, '{n} sets · {v} kg', {'n': d.sets, 'v': fmtInt(d.volume)}) : tr(context, d.missed ? 'Missed' : 'Planned')}',
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: d == null ? null : () => _showDay(context, iso, d),
          child: Container(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(6),
              border: iso == today ? Border.all(color: p.ink, width: 2) : border,
            ),
            alignment: Alignment.center,
            child: Text('$day',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabular,
                  color: lv >= 3 ? Colors.white : (lv == 0 ? p.muted : p.ink),
                )),
          ),
        ),
      );
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: T('TRAINING CALENDAR', style: headingStyle(context, size: 18))),
            IconButton(
              tooltip: tr(context, 'Previous month'),
              visualDensity: VisualDensity.compact,
              icon: Icon(Directionality.of(context) == TextDirection.rtl ? Icons.chevron_right : Icons.chevron_left),
              onPressed: () => _shift(-1),
            ),
            Text('${monthName(first)} ${month.year}', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(
              tooltip: tr(context, 'Next month'),
              visualDensity: VisualDensity.compact,
              icon: Icon(Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right),
              onPressed: thisMonth ? null : () => _shift(1),
            ),
          ]),
          const SizedBox(height: 2),
          Text(
            [
              trained.length == 1 ? tr(context, '1 training day') : tr(context, '{n} training days', {'n': trained.length}),
              if (totalVol > 0) tr(context, '{v} t lifted', {'v': fmt1(totalVol / 1000)}),
              if (missed > 0) tr(context, '{n} missed', {'n': missed}),
            ].join(' · '),
            style: TextStyle(color: p.muted, fontSize: 12.5, fontFeatures: kTabular),
          ),
          const SizedBox(height: 10),
          Row(children: [
            for (final (i, w) in (dateLang == 'ar' ? _weekdaysAr : _weekdaysEn).indexed) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: Center(child: Text(w, style: eyebrowStyle(context)))),
            ],
          ]),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (var d = 1; d <= daysIn; d++) cell(d),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            T('Less', style: TextStyle(color: p.muted, fontSize: 11.5)),
            const SizedBox(width: 4),
            for (final lv in [0, 1, 2, 3, 4])
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: lv == 0 ? p.sunk : heat.withAlpha(const [0, 70, 120, 185, 255][lv]),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            const SizedBox(width: 4),
            T('More', style: TextStyle(color: p.muted, fontSize: 11.5)),
            const Spacer(),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(border: Border.all(color: p.red, width: 1.5), borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 4),
            T('Missed', style: TextStyle(color: p.muted, fontSize: 11.5)),
          ]),
        ],
      ),
    );
  }

  void _showDay(BuildContext context, String iso, TrainingDay d) {
    final store = StoreScope.read(context);
    final p = Palette.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(weekdayDate(iso), style: headingStyle(ctx, size: 18)),
          const SizedBox(height: 8),
          for (final w in d.workouts)
            Builder(builder: (ctx) {
              final st = store.stats(w);
              final inActive = store.workout(w.id) != null;
              final status = store.statusOf(w);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  status == 'done' ? Icons.check_circle : (status == 'missed' ? Icons.cancel_outlined : Icons.fitness_center),
                  color: status == 'done' ? p.ok : (status == 'missed' ? p.red : p.muted),
                ),
                title: Text(tr(ctx, w.title), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  st.done > 0
                      ? tr(ctx, '{n} sets · {v} kg', {'n': st.done, 'v': fmtInt(st.volume)})
                      : tr(ctx, status == 'missed' ? 'Missed' : 'Planned'),
                  style: const TextStyle(fontFeatures: kTabular),
                ),
                trailing: inActive ? const Icon(Icons.chevron_right) : null,
                onTap: !inActive
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => WorkoutScreen(workoutId: w.id)));
                      },
              );
            }),
        ]),
      ),
    );
  }
}

/// This week's hard sets by area, compared with last week, plus fatigue warnings.
class WeekLoadCard extends StatelessWidget {
  const WeekLoadCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final w = store.week;
    final load = store.weekLoad(w);
    final areas = {...load.sets.keys, ...load.prevSets.keys}.toList()
      ..sort((a, b) => (load.sets[b] ?? 0).compareTo(load.sets[a] ?? 0));
    final most = [for (final a in areas) (load.sets[a] ?? 0) > (load.prevSets[a] ?? 0) ? (load.sets[a] ?? 0) : (load.prevSets[a] ?? 0)]
        .fold<int>(1, (a, b) => a > b ? a : b);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WEEK $w LOAD', style: headingStyle(context, size: 18)),
          const SizedBox(height: 2),
          T('Hard sets by area. The grey bar is last week. Change the week on the Program tab.',
              style: TextStyle(color: p.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          if (areas.isEmpty)
            T('No sets logged this week yet.', style: TextStyle(color: p.muted, fontSize: 13)),
          for (final a in areas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                SizedBox(width: 86, child: Text(a, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final now = load.sets[a] ?? 0, before = load.prevSets[a] ?? 0;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(height: 8, width: c.maxWidth * now / most, color: p.navy == Palette.dark.navy ? p.blue : p.navy),
                      const SizedBox(height: 2),
                      Container(height: 4, width: c.maxWidth * before / most, color: p.line),
                    ]);
                  }),
                ),
                SizedBox(
                  width: 52,
                  child: Text('${load.sets[a] ?? 0} / ${load.prevSets[a] ?? 0}',
                      textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5, fontFeatures: kTabular)),
                ),
              ]),
            ),
          for (final msg in load.warnings)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.warn.withAlpha(24),
                border: Border.all(color: p.warn.withAlpha(120)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_rounded, color: p.warn, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Progress for any exercise the lifter picks, from any program (custom ones included).
class ExerciseProgressSection extends StatelessWidget {
  const ExerciseProgressSection({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final logged = {for (final e in store.loggedExercises()) e.key: e};
    final tracked = store.trackedExercises;
    if (store.readOnly && tracked.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: T('EXERCISE PROGRESS', style: headingStyle(context, size: 18))),
                if (!store.readOnly && logged.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => showExercisePicker(context, store),
                    icon: const Icon(Icons.tune, size: 18),
                    label: const T('Choose'),
                  ),
              ]),
              const SizedBox(height: 2),
              T(
                logged.isEmpty
                    ? 'Log any exercise and you can follow its progress here.'
                    : tracked.isEmpty
                        ? 'Pick any exercise you have logged, from any program, to see a chart of it.'
                        : 'Your chosen exercises, from every program you have logged.',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final k in tracked) ...[
          ExerciseProgressCard(
            exerciseKey: k,
            name: logged[k]?.name ?? _nameFor(store, k),
            barbell: _def(store, k)?.barbell ?? false,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  /// Name for a tracked exercise that has no logged sets any more.
  static String _nameFor(AppStore store, String key) =>
      _def(store, key)?.name ?? (key.startsWith('name:') ? key.substring(5) : key);

  static ExerciseDef? _def(AppStore store, String key) {
    for (final d in [...kLibrary, ...store.customExercises]) {
      if (d.id == key) return d;
    }
    return null;
  }
}

/// Bottom sheet with every logged exercise and a checkbox to follow it.
Future<void> showExercisePicker(BuildContext context, AppStore store) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ExercisePicker(store: store),
  );
}

class _ExercisePicker extends StatefulWidget {
  final AppStore store;
  const _ExercisePicker({required this.store});

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final h = MediaQuery.of(context).size.height;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final q = query.trim().toLowerCase();
        final all = widget.store.loggedExercises();
        final shown = [
          for (final e in all)
            if (q.isEmpty || e.name.toLowerCase().contains(q) || tr(context, e.name).toLowerCase().contains(q)) e
        ];
        return SizedBox(
          height: h * 0.75,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: T('CHOOSE EXERCISES', style: headingStyle(context, size: 18)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: T('Each one you tick gets its own progress chart.',
                    style: TextStyle(color: p.muted, fontSize: 12.5)),
              ),
              if (all.length > 6)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: tr(context, 'Find an exercise'),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(children: [
                  for (final e in shown)
                    CheckboxListTile(
                      value: widget.store.trackedExercises.contains(e.key),
                      onChanged: (_) => widget.store.toggleTracked(e.key),
                      title: Text(tr(context, e.name)),
                      subtitle: Text(sessionsText(context, e.sessions),
                          style: TextStyle(color: p.muted, fontSize: 12.5)),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: T('No logged exercise matches.', style: TextStyle(color: p.muted)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const T('Done')),
              ),
            ]),
          ),
        );
      },
    );
  }
}

String sessionsText(BuildContext context, int n) =>
    n == 1 ? tr(context, '1 session') : tr(context, '{n} sessions', {'n': n});

enum _Metric { e1rm, top, volume, reps }

/// One chosen exercise: latest value, change since the first session, and a chart over time.
class ExerciseProgressCard extends StatefulWidget {
  final String exerciseKey;
  final String name;
  /// Barbell lifts open on the estimated max; other work on the top set.
  final bool barbell;
  const ExerciseProgressCard({super.key, required this.exerciseKey, required this.name, this.barbell = false});

  @override
  State<ExerciseProgressCard> createState() => _ExerciseProgressCardState();
}

class _ExerciseProgressCardState extends State<ExerciseProgressCard> {
  _Metric? metric;

  static const _labels = {
    _Metric.e1rm: 'e1RM',
    _Metric.top: 'Top set',
    _Metric.volume: 'Volume',
    _Metric.reps: 'Reps',
  };

  static double? _value(ExerciseSession s, _Metric m) => switch (m) {
        _Metric.e1rm => s.e1rm == null ? null : r25(s.e1rm!),
        _Metric.top => s.topKg,
        _Metric.volume => s.volume > 0 ? s.volume : null,
        _Metric.reps => s.bestReps.toDouble(),
      };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = Palette.of(context);
    final accent = p.navy == Palette.dark.navy ? p.blue : p.navy;
    final history = store.exerciseHistory(widget.exerciseKey);
    // Only offer what the log can show: bodyweight work has reps but no weight.
    final available = [
      for (final m in _Metric.values)
        if (m == _Metric.reps || history.any((s) => _value(s, m) != null)) m
    ];
    final preferred = widget.barbell ? _Metric.e1rm : _Metric.top;
    final m = metric != null && available.contains(metric)
        ? metric!
        : available.contains(preferred)
            ? preferred
            : available.first;
    final unit = m == _Metric.reps ? tr(context, 'reps') : tr(context, 'kg');
    final series = [
      for (final s in history)
        if (_value(s, m) case final v?) (date: s.date, v: v)
    ];
    final first = series.isEmpty ? null : series.first;
    final last = series.isEmpty ? null : series.last;
    final change = first == null || series.length < 2 ? null : last!.v - first.v;
    final lastSession = history.isEmpty ? null : history.last;

    final span = first == null ? 7 : daysBetween(first.date, last!.date).clamp(7, 100000);
    final pts = [for (final s in series) ChartPoint(daysBetween(first!.date, s.date).toDouble(), s.v)];
    final whole = m == _Metric.reps;
    final vals = series.map((s) => s.v).toList();
    final big = vals.isEmpty ? 0.0 : vals.reduce((a, b) => a > b ? a : b);
    final (lo0, hi, step) = vals.isEmpty
        ? (0.0, whole ? 10.0 : 100.0, whole ? 2.0 : 20.0)
        : niceRange(vals, whole ? 1 : big * 0.05,
            unit: whole ? 1 : (big >= 2000 ? 500 : big >= 300 ? 25 : 5), minSpan: whole ? 5 : 20);
    final lo = lo0 < 0 ? 0.0 : lo0;
    String show(double v) => whole ? v.round().toString() : fmt(v);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(context, widget.name),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [
                    sessionsText(context, history.length),
                    if (lastSession != null && lastSession.topKg != null)
                      tr(context, 'last {kg} kg × {reps}', {'kg': fmt(lastSession.topKg!), 'reps': lastSession.topReps}),
                    if (lastSession != null && lastSession.topKg == null)
                      tr(context, 'last {n} reps', {'n': lastSession.bestReps}),
                  ].join(' · '),
                  style: TextStyle(color: p.muted, fontSize: 12.5, fontFeatures: kTabular),
                ),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: last == null ? '—' : show(last.v),
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
                  TextSpan(text: ' $unit', style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w600)),
                ]),
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontFeatures: kTabular),
              ),
              if (change != null)
                Text(
                  '${change > 0 ? '+' : change < 0 ? '−' : '±'}${show(change.abs())} $unit',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabular,
                    color: change > 0 ? p.ok : change < 0 ? p.red : p.muted,
                  ),
                ),
            ]),
            if (!store.readOnly)
              IconButton(
                tooltip: tr(context, 'Stop following'),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: p.muted),
                onPressed: () => store.toggleTracked(widget.exerciseKey),
              ),
          ]),
          const SizedBox(height: 8),
          if (available.length > 1)
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final x in available)
                ChoiceChip(
                  label: T(_labels[x]!, style: const TextStyle(fontSize: 13)),
                  selected: x == m,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  onSelected: (_) => setState(() => metric = x),
                ),
            ]),
          const SizedBox(height: 10),
          LineChart(
            points: pts,
            xMin: 0,
            xMax: span.toDouble(),
            yMin: lo,
            yMax: hi,
            yStep: step,
            xLabels: first == null ? const ['', ''] : [shortDate(first.date), shortDate(addDays(first.date, span))],
            color: accent,
            guides: [if (first != null && series.length > 1) GuideLine(first.v, tr(context, 'first'), p.muted)],
            emptyText: tr(context, 'Log this exercise to start the line'),
          ),
          if (m == _Metric.e1rm)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: T('Best estimated max of each session, from weight, reps and RPE.',
                  style: TextStyle(color: p.muted, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
