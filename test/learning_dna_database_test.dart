import 'package:elab_app/features/offline/offline_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late OfflineDatabase db;
  setUp(() => db = OfflineDatabase(sqlite3.openInMemory()));
  tearDown(() => db.close());

  test(
    'Learning DNA cache and attempts are scoped to the student and class',
    () {
      db.saveLearningDna('account', 'student-a', '10', 'math', {
        'chapters': [
          {'chapter_id': 1},
        ],
      });
      expect(
        db.learningDna('account', 'student-a', '10', 'math')?['chapters'],
        hasLength(1),
      );
      expect(db.learningDna('account', 'student-b', '10', 'math'), isNull);
      expect(db.learningDna('account', 'student-a', '9', 'math'), isNull);
      expect(
        db.learningDna('other-account', 'student-a', '10', 'math'),
        isNull,
      );
      db.saveAttempt(
        'account',
        '17:4',
        {
          'kind': 'quiz',
          'pack_id': 'pack',
          'activity_id': '100',
          'activity_name': 'Numbers',
        },
        {'correct': 0, 'total': 5},
      );
      final attempt = db.learningDnaAttempts('account', '17:4').single;
      expect(attempt['correct'], 0);
      expect(attempt['sync_status'], 'pending');
      expect((attempt['event'] as Map)['activity_name'], 'Numbers');
      expect(db.learningDnaAttempts('account', '18:4'), isEmpty);
      expect(db.learningDnaAttempts('other-account', '17:4'), isEmpty);
    },
  );
}
