import 'package:flutter_test/flutter_test.dart';
import 'package:meet_prep_log/core/models.dart';
import 'package:meet_prep_log/core/store.dart';
import 'package:meet_prep_log/core/templates.dart';

void main() {
  test('a set video and its marks survive JSON', () {
    final v = SetVideo(id: 'v1', local: '/data/set_videos/v1.mp4', durationMs: 4200, marks: [
      VideoMark(ms: 1840, label: 'Depth'),
      VideoMark(ms: 3100, label: 'Lockout'),
    ]);
    final set = LoggedSet(w: '140', r: '3', rpe: '8', status: 1, video: v);
    final back = LoggedSet.fromJson(set.toJson());
    expect(back.video!.id, 'v1');
    expect(back.video!.local, '/data/set_videos/v1.mp4');
    expect(back.video!.shared, isFalse);
    expect(back.video!.durationMs, 4200);
    expect([for (final m in back.video!.marks) m.label], ['Depth', 'Lockout']);
    expect(LoggedSet.fromJson({'w': '100'}).video, isNull);
  });

  test('a set with only a video is not empty', () {
    expect(LoggedSet().isEmpty, isTrue);
    expect(LoggedSet(video: SetVideo(id: 'v')).isEmpty, isFalse);
  });

  test('the store attaches, changes and lists set videos', () {
    final store = AppStore(readOnly: true);
    store.addAssignedProgram(templateById('meet-prep-8').build('2026-11-10', 8).toJson());
    final w = store.active!.workouts.firstWhere((x) => x.exercises.any((e) => e.lift != null));
    final e = w.exercises.firstWhere((x) => x.lift != null);

    store.setSetVideo(w.id, e.id, 0, SetVideo(id: 'v1', local: '/clips/v1.mp4'));
    expect(store.setVideo(w.id, e.id, 0)!.id, 'v1');
    expect(store.videoFiles, {'/clips/v1.mp4'});

    store.updateSetVideo(w.id, e.id, 0, (v) => v.remote = 'user/v1.mp4');
    expect(store.setVideo(w.id, e.id, 0)!.shared, isTrue);

    store.setSetVideo(w.id, e.id, 0, null);
    expect(store.setVideo(w.id, e.id, 0), isNull);
    expect(store.videoFiles, isEmpty);
  });

  test('a program sent by a coach never carries videos', () {
    final src = templateById('meet-prep-8').build('2026-11-10', 8);
    final e = src.workouts.first.exercises.first;
    e.log = [LoggedSet(w: '100', r: '5', video: SetVideo(id: 'v9', local: '/x.mp4'))];
    final sent = AppStore.planOnly(src, '2026-11-17');
    expect(sent.workouts.first.exercises.first.log, isEmpty);
  });
}
