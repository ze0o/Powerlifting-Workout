// Share cards: a PR, a meet result or a week of training as a 4:5 image
// (1080 × 1350, the Instagram feed size) sent through the phone's share sheet.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/calc.dart';
import '../../core/models.dart';
import '../../core/store.dart';
import '../../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';

// Cards keep the scoreboard look in light and dark mode alike.
const _navy = Color(0xFF0C2340);
const _navyDeep = Color(0xFF081A31);
const _red = Color(0xFFC8102E);
const _muted = Color(0xFFA9B8CF);
const _liftColors = {'squat': Color(0xFFF0505F), 'bench': Color(0xFF6E9CF0), 'deadlift': Color(0xFFE2B53C)};

const double _w = 360, _h = 450; // logical size; rendered at 3x

/// Opens a preview of [card] with a Share button.
Future<void> showShareCard(BuildContext context, {required Widget card, required String fileName, String? text}) {
  return Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _SharePreview(card: card, fileName: fileName, text: text),
  ));
}

class _SharePreview extends StatefulWidget {
  final Widget card;
  final String fileName;
  final String? text;
  const _SharePreview({required this.card, required this.fileName, this.text});

  @override
  State<_SharePreview> createState() => _SharePreviewState();
}

class _SharePreviewState extends State<_SharePreview> {
  final _key = GlobalKey();
  bool busy = false;

  Future<void> _share() async {
    setState(() => busy = true);
    // Where the share sheet anchors on tablets; read before any await.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) throw StateError('no image');
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: '${widget.fileName}.png')],
        fileNameOverrides: ['${widget.fileName}.png'],
        text: widget.text,
        sharePositionOrigin: origin,
      ));
    } catch (e) {
      if (mounted) toast(context, tr(context, 'Could not share the image.'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const T('Share')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _key,
                    child: SizedBox(width: _w, height: _h, child: widget.card),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.ios_share, size: 18),
                label: const T('Share image'),
                onPressed: busy ? null : _share,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------- the frame every card shares ----------

class _Frame extends StatelessWidget {
  final String eyebrow;
  final String title;
  final Widget child;
  final String footer;
  const _Frame({required this.eyebrow, required this.title, required this.child, this.footer = ''});

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return DefaultTextStyle(
      style: const TextStyle(color: Colors.white, fontFeatures: kTabular),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_navy, _navyDeep]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(height: 6, color: _red),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(eyebrow,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: rtl ? 0 : 1.6, color: _muted)),
                const SizedBox(height: 4),
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, height: 1.1, letterSpacing: rtl ? 0 : .4)),
                const SizedBox(height: 14),
                Expanded(child: child),
                Container(height: 1, color: Colors.white.withAlpha(40)),
                const SizedBox(height: 10),
                Row(children: [
                  Container(width: 10, height: 10, decoration: const BoxDecoration(color: _red, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('MEET PREP LOG',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: rtl ? 0 : 1.4)),
                  const Spacer(),
                  Text(footer, style: const TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

Widget _liftLabel(BuildContext context, String lift, {double size = 11}) => Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 4, height: size + 4, color: _liftColors[lift]),
      const SizedBox(width: 6),
      Text(tr(context, kLiftNames[lift]!).toUpperCase(),
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: _muted, letterSpacing: .8)),
    ]);

// Numbers with their unit always read left to right ("0.8 t", "1 / 3"), also in Arabic.
Widget _big(String value, {double size = 64, String unit = 'kg'}) => Text.rich(
      textDirection: TextDirection.ltr,
      TextSpan(children: [
        TextSpan(text: value, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1)),
        if (unit.isNotEmpty)
          TextSpan(text: ' $unit', style: TextStyle(fontSize: size * .3, fontWeight: FontWeight.w700, color: _muted)),
      ]),
    );

// ---------- PR ----------

/// One personal record: "SQUAT · 3RM · 180 kg".
class PrShareCard extends StatelessWidget {
  final String lift;
  final String kind; // '1RM' | '3RM' | '5RM' | 'e1RM'
  final PersonalRecord record;
  final String athlete;
  const PrShareCard({super.key, required this.lift, required this.kind, required this.record, required this.athlete});

  @override
  Widget build(BuildContext context) {
    final kg = kind == 'e1RM' ? r25(record.kg) : record.kg;
    final what = kind == 'e1RM' ? tr(context, 'ESTIMATED MAX') : tr(context, 'NEW {kind}', {'kind': kind});
    return _Frame(
      eyebrow: tr(context, 'PERSONAL RECORD'),
      title: athlete.isEmpty ? tr(context, 'New personal record') : athlete.toUpperCase(),
      footer: weekdayDate(record.date),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Spacer(),
        _liftLabel(context, lift, size: 14),
        const SizedBox(height: 10),
        Text(what, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _red, letterSpacing: 1)),
        const SizedBox(height: 4),
        _big(fmt(kg), size: 86),
        const SizedBox(height: 8),
        if (record.reps.isNotEmpty)
          Text(kind == 'e1RM' ? tr(context, 'From {set}', {'set': record.reps}) : tr(context, '{kg} kg × {reps}', {'kg': fmt(record.kg), 'reps': record.reps}),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _muted)),
        const Spacer(flex: 2),
      ]),
    );
  }
}

/// Best 1RM and estimated max for all three lifts.
class RecordsShareCard extends StatelessWidget {
  final Map<String, Map<String, PersonalRecord?>> records;
  final String athlete;
  const RecordsShareCard({super.key, required this.records, required this.athlete});

  @override
  Widget build(BuildContext context) {
    double? best(String l) {
      final a = records[l]?['1RM']?.kg, e = records[l]?['e1RM']?.kg;
      return a ?? (e == null ? null : r25(e));
    }

    final all = [for (final l in kLifts) best(l)];
    final total = all.every((v) => v != null) ? all.fold<double>(0, (a, v) => a + v!) : null;
    return _Frame(
      eyebrow: tr(context, 'PERSONAL RECORDS'),
      title: athlete.isEmpty ? tr(context, 'My best lifts') : athlete.toUpperCase(),
      footer: shortDate(todayIso()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in kLifts) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: _liftLabel(context, l, size: 13)),
            _big(best(l) == null ? '—' : fmt(best(l)!), size: 38),
          ]),
          if (records[l]?['e1RM'] != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(tr(context, 'Estimated max {n} kg', {'n': fmt(r25(records[l]!['e1RM']!.kg))}),
                  style: const TextStyle(fontSize: 11.5, color: _muted)),
            ),
          const SizedBox(height: 12),
        ],
        const Spacer(),
        if (total != null)
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
                child: Text(tr(context, 'TOTAL'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _red, letterSpacing: 1))),
            _big(fmt(total), size: 44),
          ]),
        const SizedBox(height: 8),
      ]),
    );
  }
}

// ---------- meet ----------

/// A meet result: best lifts, every attempt's lights, total and points.
class MeetShareCard extends StatelessWidget {
  final Meet meet;
  final String athlete;
  final String? points; // e.g. "GL points 78.4"
  const MeetShareCard({super.key, required this.meet, required this.athlete, this.points});

  @override
  Widget build(BuildContext context) {
    final total = meet.total;
    return _Frame(
      eyebrow: [meet.federation, weekdayDate(meet.date)].where((s) => s.isNotEmpty).join(' · ').toUpperCase(),
      title: meet.name.toUpperCase(),
      footer: athlete,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in kLifts) ...[
          Row(children: [
            Expanded(child: _liftLabel(context, l, size: 12)),
            for (final a in meet.attempts[l]!)
              Container(
                width: 58,
                margin: const EdgeInsetsDirectional.only(start: 6),
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: !a.decided ? Colors.white.withAlpha(14) : (a.good ? Colors.white.withAlpha(40) : _red.withAlpha(70)),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Column(children: [
                  Text(a.kg.trim().isEmpty ? '—' : a.kg.trim(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        decoration: a.decided && !a.good ? TextDecoration.lineThrough : null,
                        color: a.decided && !a.good ? _muted : Colors.white,
                      )),
                  const SizedBox(height: 2),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (final light in a.lights)
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: light == 1 ? Colors.white : (light == 2 ? _red : Colors.white.withAlpha(40)),
                        ),
                      ),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 10),
        ],
        const Spacer(),
        Text(tr(context, 'TOTAL'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _red, letterSpacing: 1)),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _big(total == null ? '—' : fmt(total), size: 60),
          const Spacer(),
          if (points != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(points!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
        ]),
        if (meet.weighInKg != null)
          Text(tr(context, 'Bodyweight {n} kg', {'n': fmt(meet.weighInKg!)}), style: const TextStyle(fontSize: 12, color: _muted)),
        const SizedBox(height: 8),
      ]),
    );
  }
}

// ---------- week ----------

/// A week of training: sessions, sets, tonnage and the heaviest set per lift.
class WeekShareCard extends StatelessWidget {
  final String program;
  final int week;
  final int weeks;
  final String weekLabel;
  final String range;
  final WeekSummary summary;
  const WeekShareCard({
    super.key,
    required this.program,
    required this.week,
    required this.weeks,
    required this.weekLabel,
    required this.range,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    final s = summary;
    Widget stat(String label, String value, {String unit = ''}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _muted, letterSpacing: .8)),
            const SizedBox(height: 2),
            _big(value, size: 30, unit: unit),
          ]),
        );
    return _Frame(
      eyebrow: '${tr(context, 'WEEK {n} OF {m}', {'n': week, 'm': weeks})}${weekLabel.isEmpty ? '' : ' · ${tr(context, weekLabel).toUpperCase()}'}',
      title: tr(context, program).toUpperCase(),
      footer: range,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          stat(tr(context, 'SESSIONS'), '${s.done}', unit: '/ ${s.sessions}'),
          stat(tr(context, 'SETS'), '${s.sets}'),
          stat(tr(context, 'TONNAGE'), fmt1(s.volume / 1000), unit: 't'),
        ]),
        const SizedBox(height: 18),
        Text(tr(context, 'HEAVIEST SETS'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _red, letterSpacing: 1)),
        const SizedBox(height: 8),
        for (final l in kLifts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: _liftLabel(context, l, size: 12)),
              Text(
                s.top[l] == null ? '—' : tr(context, '{kg} kg × {reps}', {'kg': fmt(s.top[l]!.kg), 'reps': s.top[l]!.reps}),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ]),
          ),
        const Spacer(),
        if (s.readiness != null)
          Text(tr(context, 'Average readiness {n}/100', {'n': s.readiness!.round()}),
              style: const TextStyle(fontSize: 12.5, color: _muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
      ]),
    );
  }
}

// ---------- entry points ----------

String _slug(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

Future<void> sharePr(BuildContext context, String lift, String kind, PersonalRecord r) {
  final store = StoreScope.read(context);
  final kg = kind == 'e1RM' ? r25(r.kg) : r.kg;
  return showShareCard(
    context,
    card: PrShareCard(lift: lift, kind: kind, record: r, athlete: store.profile.name),
    fileName: 'pr-$lift-${kind.toLowerCase()}-${r.date}',
    text: tr(context, 'New {lift} {kind}: {kg} kg', {'lift': tr(context, kLiftNames[lift]!).toLowerCase(), 'kind': kind, 'kg': fmt(kg)}),
  );
}

Future<void> shareRecords(BuildContext context) {
  final store = StoreScope.read(context);
  return showShareCard(
    context,
    card: RecordsShareCard(records: {for (final l in kLifts) l: store.personalRecords(l)}, athlete: store.profile.name),
    fileName: 'records-${todayIso()}',
  );
}

Future<void> shareMeet(BuildContext context, Meet m) {
  final store = StoreScope.read(context);
  final total = m.total, bw = m.weighInKg;
  final pts = (total == null || bw == null) ? null : store.points(total, bw);
  return showShareCard(
    context,
    card: MeetShareCard(
      meet: m,
      athlete: store.profile.name,
      points: pts == null ? null : '${tr(context, store.pointsName)} ${pts.toStringAsFixed(1)}',
    ),
    fileName: 'meet-${_slug(m.name)}-${m.date}',
    text: total == null ? m.name : tr(context, '{name}: {kg} kg total', {'name': m.name, 'kg': fmt(total)}),
  );
}

Future<void> shareWeek(BuildContext context, int week) {
  final store = StoreScope.read(context);
  final p = store.active;
  if (p == null) return Future.value();
  final (a, b) = store.weekRange(week);
  return showShareCard(
    context,
    card: WeekShareCard(
      program: p.name,
      week: week,
      weeks: p.weeks,
      weekLabel: p.weekLabel(week),
      range: '${shortDate(a)} – ${shortDate(b)}',
      summary: store.weekSummary(week),
    ),
    fileName: 'week-$week-${_slug(p.name)}',
  );
}
