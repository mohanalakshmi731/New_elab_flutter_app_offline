import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:elab_app/core/network/api_client.dart';
import 'package:elab_app/data/models/session.dart';
import 'package:elab_app/data/services/services.dart';
import 'package:elab_app/features/mathzoro/learning_dna_page.dart';
import 'package:elab_app/features/offline/offline_database.dart';
import 'package:elab_app/features/offline/offline_service.dart';
import 'package:elab_app/features/offline/prepared_catalog.dart';
import 'package:elab_app/features/student_activity/zsl_activity_controller.dart';
import 'package:elab_app/state/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/sqlite3.dart';

const student = SessionState(
  userInfo: UserInfo(
    id: 17,
    username: 'student',
    token: 'token',
    instituteId: 2,
    zsl: 42,
    role: Role.student,
  ),
);

class FakeCatalog extends ZslService {
  FakeCatalog(ApiClient api) : super(api, () => student);
  @override
  Future<dynamic> getSubjectPerformance(
    Object instituteId,
    Object classesId,
    Object subjectId,
    Object subUserId,
  ) async => {
    'chapters': [
      {
        'chapter_name': 'Real Numbers',
        'activities': [
          {
            'activity_id': 101,
            'activity_name':
                'Factor Space Academy: Fundamental Theorem of Arithmetic',
            'earned_tickets': 2,
            'attempted_quiz': true,
          },
        ],
      },
    ],
  };
  @override
  Future<dynamic> getClass([Object? instituteId, Object? zslId]) async => [
    {'id': 8, 'name': 'Class 8', 'class_level': 8},
  ];
  @override
  Future<dynamic> getAllSubjects(Object instituteId, Object classId) async => [
    {'id': 80, 'name': 'Mathematics'},
  ];
  @override
  Future<dynamic> getAllChapters(
    Object instituteId,
    Object classId,
    Object subjectId,
  ) async => [
    {'id': 800, 'name': 'A Square and a Cube'},
  ];
  @override
  Future<dynamic> getChapterLinks(
    Object instituteId,
    Object chapterId, [
    Object? languageId,
    Object? subUserId,
  ]) async => [
    {
      'id': 8000,
      'name': 'Roots',
      'activities': [
        {'id': 1234, 'mapping_id': 2661, 'name': 'Cube Roots'},
      ],
    },
  ];
}

class FakeScienceCatalog extends FakeCatalog {
  FakeScienceCatalog(ApiClient api) : super(api);
  @override
  Future<dynamic> getSubjectPerformance(
    Object instituteId,
    Object classesId,
    Object subjectId,
    Object subUserId,
  ) async => {
    'chapters': [
      {
        'chapter_name': 'Chemical Reactions and Equations',
        'activities': [
          {
            'activity_id': 2017,
            'activity_name': 'The Iron Steam Challenge',
            'earned_tickets': 2,
            'attempted_quiz': true,
          },
        ],
      },
    ],
  };
  @override
  Future<dynamic> getClass([Object? instituteId, Object? zslId]) async => [
    {'id': 9, 'name': 'Class 9', 'class_level': 9},
  ];
  @override
  Future<dynamic> getAllSubjects(Object instituteId, Object classId) async => [
    {'id': 90, 'name': 'Science'},
  ];
  @override
  Future<dynamic> getAllChapters(
    Object instituteId,
    Object classId,
    Object subjectId,
  ) async => [
    {'id': 900, 'name': 'Atoms and Molecules'},
  ];
  @override
  Future<dynamic> getChapterLinks(
    Object instituteId,
    Object chapterId, [
    Object? languageId,
    Object? subUserId,
  ]) async => [
    {
      'id': 9000,
      'name': 'Atoms',
      'activities': [
        {'id': 4321, 'mapping_id': 4020, 'name': 'Conservation of Mass'},
      ],
    },
  ];
}

class StalledPerformance extends FakeCatalog {
  StalledPerformance(ApiClient api) : super(api);
  @override
  Future<dynamic> getSubjectPerformance(
    Object instituteId,
    Object classesId,
    Object subjectId,
    Object subUserId,
  ) => Completer<dynamic>().future;
}

void main() {
  testWidgets('shows available results when the server does not respond', (
    tester,
  ) async {
    final db = OfflineDatabase(sqlite3.openInMemory());
    final api = ApiClient(
      tokenReader: () => 'token',
      onUnauthorized: () async {},
    );
    final service = OfflineService(() => student, () => api, () async => db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSessionProvider.overrideWithValue(student),
          offlineServiceProvider.overrideWithValue(service),
          zslServiceProvider.overrideWithValue(StalledPerformance(api)),
          preparedOfflineCatalogProvider.overrideWith(
            (ref) async => PreparedCatalog([]),
          ),
        ],
        child: MaterialApp(
          home: LearningDnaPage(
            classId: '10',
            subjectId: '20',
            mappingLoader: () async => [],
            performance: {
              'chapters': [
                {
                  'chapter_name': 'Numbers',
                  'activities': [
                    {
                      'activity_name': 'Saved quiz',
                      'earned_tickets': 2,
                      'attempted_quiz': true,
                    },
                  ],
                },
              ],
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('Saved quiz'), findsOneWidget);
    expect(find.textContaining('Showing saved results'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    db.close();
  });

  testWidgets('server quiz score opens its mapped online practice', (
    tester,
  ) async {
    final db = OfflineDatabase(sqlite3.openInMemory());
    final api = ApiClient(
      tokenReader: () => 'token',
      onUnauthorized: () async {},
    );
    final service = OfflineService(() => student, () => api, () async => db);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => LearningDnaPage(
            performance: null,
            classId: '10',
            subjectId: '20',
            mappingLoader: () async =>
                jsonDecode(
                      File(
                        'assets/learning_dna/activity_mapping.json',
                      ).readAsStringSync(),
                    )
                    as List<dynamic>,
          ),
        ),
        GoRoute(
          path: '/activitylibrary',
          builder: (_, __) => const Scaffold(body: Text('Practice opened')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSessionProvider.overrideWithValue(student),
          offlineServiceProvider.overrideWithValue(service),
          zslServiceProvider.overrideWithValue(FakeCatalog(api)),
          preparedOfflineCatalogProvider.overrideWith(
            (ref) async => PreparedCatalog([]),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final quiz = find.text(
      'Factor Space Academy: Fundamental Theorem of Arithmetic',
    );
    expect(quiz, findsOneWidget);
    await tester.tap(quiz);
    await tester.pumpAndSettle();
    expect(find.text('Cube Roots'), findsOneWidget);
    final tile = find.ancestor(
      of: find.text('Cube Roots'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: tile, matching: find.text('Open online')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Practice opened'), findsOneWidget);
    final context = ProviderScope.containerOf(
      tester.element(find.text('Practice opened')),
    ).read(zslActivityProvider.notifier).selectedActivityContext;
    expect(context?['activityId'], 1234);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    db.close();
  });
  testWidgets('science quiz opens a mapped science activity online', (
    tester,
  ) async {
    final db = OfflineDatabase(sqlite3.openInMemory());
    final api = ApiClient(
      tokenReader: () => 'token',
      onUnauthorized: () async {},
    );
    final service = OfflineService(() => student, () => api, () async => db);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => LearningDnaPage(
            performance: null,
            classId: '10',
            subjectId: '20',
            subject: 'science',
            mappingLoader: () async =>
                jsonDecode(
                      File(
                        'assets/learning_dna/science_mapping.json',
                      ).readAsStringSync(),
                    )
                    as List<dynamic>,
          ),
        ),
        GoRoute(
          path: '/activitylibrary',
          builder: (_, __) => const Scaffold(body: Text('Practice opened')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialSessionProvider.overrideWithValue(student),
          offlineServiceProvider.overrideWithValue(service),
          zslServiceProvider.overrideWithValue(FakeScienceCatalog(api)),
          preparedOfflineCatalogProvider.overrideWith(
            (ref) async => PreparedCatalog([]),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final quiz = find.text('The Iron Steam Challenge');
    expect(quiz, findsOneWidget);
    await tester.tap(quiz);
    await tester.pumpAndSettle();
    expect(find.text('The Conservation of Mass Lab'), findsOneWidget);
    final tile = find.ancestor(
      of: find.text('The Conservation of Mass Lab'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: tile, matching: find.text('Open online')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Practice opened'), findsOneWidget);
    final context = ProviderScope.containerOf(
      tester.element(find.text('Practice opened')),
    ).read(zslActivityProvider.notifier).selectedActivityContext;
    expect(context?['activityId'], 4321);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    db.close();
  });
}
