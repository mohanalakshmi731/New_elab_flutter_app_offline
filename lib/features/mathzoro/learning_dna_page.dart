import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../student_activity/zsl_activity_controller.dart';
import '../offline/offline_activity_entry.dart';
import '../offline/local_activity_registry.dart';
import '../offline/offline_service.dart';
import '../offline/offline_database.dart';
import '../../core/utils/json.dart';
import '../../state/providers.dart';
import '../../data/services/services.dart';

class LearningDnaPage extends ConsumerStatefulWidget {
  const LearningDnaPage({
    super.key,
    required this.performance,
    required this.classId,
    required this.subjectId,
    this.mappingLoader,
    this.subject = 'math',
  });
  final dynamic performance;
  final String classId;
  final String subjectId;
  final String subject;
  final Future<List<dynamic>> Function()? mappingLoader;
  @override
  ConsumerState<LearningDnaPage> createState() => _LearningDnaPageState();
}

class _LearningDnaPageState extends ConsumerState<LearningDnaPage> {
  late final Future<List<dynamic>> mapping =
      widget.mappingLoader?.call() ??
      rootBundle
          .loadString(
            widget.subject == 'science'
                ? 'assets/learning_dna/science_mapping.json'
                : 'assets/learning_dna/activity_mapping.json',
          )
          .then((s) => jsonDecode(s) as List<dynamic>)
          .timeout(const Duration(seconds: 8));
  int? selectedScore;
  late Future<_DnaData> data = load();

  Future<_DnaData> load() async {
    final service = ref.read(offlineServiceProvider);
    final session = ref.read(sessionProvider);
    final student = '${session.userInfo?.zsl ?? ''}';
    final initial = asMap(widget.performance);
    var performance = initial?['chapters'] is List
        ? initial!
        : <String, dynamic>{};
    var offline = false;

    // Start both lookups together so an unavailable local database never blocks
    // online results (and a stalled network never blocks saved results).
    final databaseFuture = service.database().timeout(
      const Duration(seconds: 4),
    );
    final serverFuture = () async {
      final institute = session.userInfo?.instituteId ?? session.instituteId;
      final subUser = session.userInfo?.zsl;
      if (widget.classId.isEmpty ||
          widget.subjectId.isEmpty ||
          institute == null ||
          subUser == null ||
          '$subUser'.isEmpty) {
        return null;
      }
      try {
        final result = await ref
            .read(zslServiceProvider)
            .getSubjectPerformance(
              institute,
              widget.classId,
              widget.subjectId,
              subUser,
            )
            .timeout(const Duration(seconds: 8));
        final response = asMap(result);
        final value = asMap(response?['data']) ?? response;
        return value != null && value['chapters'] is List ? value : null;
      } catch (_) {
        return null;
      }
    }();

    OfflineDatabase? db;
    String? scope;
    final attempts = <Map<String, dynamic>>[];
    try {
      db = await databaseFuture;
      scope = service.scope;
      final cached = db.learningDna(
        scope,
        student,
        widget.classId,
        widget.subjectId,
      );
      if (initial?['chapters'] is! List && cached != null) performance = cached;
      final context = db.context(scope) ?? {};
      for (final cls in asList(
        context['classes'],
      ).map(asMap).whereType<Map<String, dynamic>>()) {
        for (final batch in asList(
          cls['batches'],
        ).map(asMap).whereType<Map<String, dynamic>>()) {
          for (final person in asList(
            batch['students'],
          ).map(asMap).whereType<Map<String, dynamic>>()) {
            if ('${person['user_id']}' != '${session.userId}') continue;
            final identity = '${person['id']}:${batch['id']}';
            attempts.addAll(db.learningDnaAttempts(scope, identity));
          }
        }
      }
    } catch (_) {
      // Offline storage is optional when the student has online results.
    }

    final server = await serverFuture;
    if (server != null) {
      performance = server;
      if (db != null && scope != null && student.isNotEmpty) {
        try {
          db.saveLearningDna(
            scope,
            student,
            widget.classId,
            widget.subjectId,
            server,
          );
        } catch (_) {
          // A cache write failure must not hide the results we already fetched.
        }
      }
    } else {
      offline = true;
    }
    return _DnaData(performance, attempts, offline);
  }

  bool _openingOnline = false;

  List<Map<String, dynamic>> _rows(dynamic response) {
    final wrapper = asMap(response);
    return asList(
      wrapper?['data'] ?? response,
    ).map(asMap).whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _openOnline(Map<String, dynamic> recommendation) async {
    if (_openingOnline) return;
    final wantedId = asInt(recommendation['catalog_mapping_id']);
    if (wantedId == null) return;
    final wantedIds = <int>{
      wantedId,
      ...asList(
        recommendation['local_mapping_ids'],
      ).map(asInt).whereType<int>(),
    };
    setState(() => _openingOnline = true);
    try {
      final session = ref.read(sessionProvider);
      final institute = session.userInfo?.instituteId ?? session.instituteId;
      if (institute == null) throw StateError('Institute is unavailable');
      final zsl = ref.read(zslServiceProvider);
      final classes = _rows(
        await zsl.getClass(institute, session.userInfo?.zsl),
      );
      final grade = asInt(recommendation['grade']);
      final candidates = <Map<String, dynamic>>[];
      for (final cls in classes) {
        final name = '${cls['name'] ?? cls['class_name'] ?? ''}';
        final classText = RegExp(
          r'(?:class|grade)\s*[-:]?\s*(\d+|viii|vii|vi|ix|x)\b',
          caseSensitive: false,
        ).firstMatch(name)?.group(1)?.toLowerCase();
        final level =
            asInt(cls['class_level']) ??
            int.tryParse(classText ?? '') ??
            const {'vi': 6, 'vii': 7, 'viii': 8, 'ix': 9, 'x': 10}[classText];
        if (level != grade) continue;
        final classId = cls['zsl_class_id'] ?? cls['id'];
        if (classId == null) continue;
        final subjects = _rows(await zsl.getAllSubjects(institute, classId));
        for (final subject in subjects) {
          final subjectName =
              '${subject['name'] ?? subject['course_title'] ?? ''}';
          final zone = '${subject['zone'] ?? ''}'.toLowerCase();
          final label = subjectName.toLowerCase();
          final accepted = widget.subject == 'science'
              ? [
                      'science',
                      'physics',
                      'chemistry',
                      'biology',
                    ].any(label.contains) ||
                    zone.contains('science')
              : label.contains('math') || zone.contains('math');
          if (!accepted) continue;
          final subjectId = subject['zsl_subject_id'] ?? subject['id'];
          if (subjectId == null) continue;
          final chapters = _rows(
            await zsl.getAllChapters(institute, classId, subjectId),
          );
          for (final chapter in chapters) {
            if (!sameName(chapter['name'], recommendation['chapter'])) continue;
            final chapterId = chapter['id'] ?? chapter['chapter_id'];
            if (chapterId == null) continue;
            final topics = _rows(
              await zsl.getChapterLinks(
                institute,
                chapterId,
                session.language.id,
                session.userInfo?.zsl,
              ),
            );
            for (final topic in topics) {
              for (final raw in asList(topic['activities'])) {
                final activity = asMap(raw);
                if (activity == null ||
                    !wantedIds.contains(localMappingId(activity)))
                  continue;
                candidates.add({
                  'classId': classId,
                  'className': name,
                  'subjectId': subjectId,
                  'subjectName': subjectName,
                  'chapterId': chapterId,
                  'chapterName': chapter['name'],
                  'topicId': topic['id'],
                  'topicName': topic['name'],
                  'activityId': activity['id'],
                  'topicImage':
                      activity['file_path'] ?? topic['file_path'] ?? '',
                  'fromRoute': session.userInfo?.isMathZoro == true
                      ? (widget.subject == 'science'
                            ? '/newlayout/newsciencezone'
                            : '/newlayout/newmathzone')
                      : (widget.subject == 'science'
                            ? '/elabssciencezone'
                            : '/elabsmathzone'),
                });
              }
            }
          }
        }
      }
      if (!mounted) return;
      if (candidates.length != 1 || candidates.single['activityId'] == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This activity is not available in your online class catalog.',
            ),
          ),
        );
        return;
      }
      ref
          .read(zslActivityProvider.notifier)
          .setActivityContext(candidates.single);
      context.go(
        session.userInfo?.isMathZoro == true
            ? '/newlayout/studentactivitypage'
            : '/activitylibrary',
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load this activity. Check your connection and try again.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _openingOnline = false);
    }
  }

  String keyOf(Object? value) => (value ?? '')
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\b(the|app|game|lab|screen)\b'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  bool sameName(Object? a, Object? b) {
    final x = keyOf(a), y = keyOf(b);
    return x.isNotEmpty &&
        y.isNotEmpty &&
        (x == y ||
            (x.length >= 8 &&
                y.length >= 8 &&
                (x.contains(y) || y.contains(x))));
  }

  bool attempted(Map<String, dynamic> row) {
    final flag = row['attempted_quiz'];
    if (flag == null) return (asDouble(row['earned_tickets']) ?? 0) > 0;
    if (flag is bool) return flag;
    if (flag is num) return flag > 0;
    return [
      'true',
      'yes',
      'y',
      '1',
    ].contains(flag.toString().trim().toLowerCase());
  }

  int scoreOf(Map<String, dynamic> row) =>
      (asDouble(row['earned_tickets']) ?? 0).toInt().clamp(0, 5);
  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(preparedOfflineCatalogProvider);
    return FutureBuilder<_DnaData>(
      future: data,
      builder: (context, state) {
        if (state.hasError)
          return Scaffold(
            appBar: AppBar(title: const Text('Your Learning DNA')),
            body: const Center(child: Text('Could not load results.')),
          );
        if (!state.hasData)
          return Scaffold(
            appBar: AppBar(title: const Text('Your Learning DNA')),
            body: const Center(child: CircularProgressIndicator()),
          );
        final dna = state.data!;
        final events = <Map<String, dynamic>>[];
        var hasUnknownZero = false;
        for (final c in asList(dna.performance['chapters'])) {
          final chapter = asMap(c) ?? {};
          for (final a in asList(chapter['activities'])) {
            final activity = asMap(a);
            if (activity != null &&
                activity['attempted_quiz'] == null &&
                (asDouble(activity['earned_tickets']) ?? 0) == 0) {
              hasUnknownZero = true;
            }
            if (activity != null && attempted(activity))
              events.add({
                ...activity,
                'chapter_name': chapter['chapter_name'],
              });
          }
        }
        for (final attempt in dna.attempts) {
          if (attempt['sync_status'] == 'rejected' ||
              attempt['total'] != 5 ||
              attempt['correct'] == null)
            continue;
          final event = asMap(attempt['event']) ?? {};
          Map<String, dynamic>? activity;
          Map<String, dynamic>? chapter;
          for (final entry in catalog.value?.entries ?? []) {
            for (final a in entry.activities) {
              if ('${a['id']}' == '${attempt['activity_id']}' &&
                  '${a['zsl_class_id']}' == widget.classId &&
                  '${a['subject_id']}' == widget.subjectId) {
                activity = a;
                for (final c in asList(
                  entry.pack['chapters'],
                ).map(asMap).whereType<Map<String, dynamic>>()) {
                  if ('${c['id']}' == '${a['chapter_id']}') chapter = c;
                }
              }
            }
          }
          if (activity == null) continue;
          final existing = events
              .where(
                (e) => '${e['activity_id']}' == '${attempt['activity_id']}',
              )
              .firstOrNull;
          final score = asDouble(attempt['correct'])?.toInt() ?? 0;
          if (existing == null) {
            events.add({
              'activity_id': attempt['activity_id'],
              'activity_name': event['activity_name'] ?? activity['name'],
              'chapter_name': chapter?['name'] ?? '',
              'earned_tickets': score,
              'provisional': true,
            });
          } else if (existing['provisional'] == true &&
              score > scoreOf(existing)) {
            existing['earned_tickets'] = score;
          } else if (existing['provisional'] != true &&
              attempt['sync_status'] != 'forwarded') {
            final previous = asDouble(existing['pending_score'])?.toInt();
            if (previous == null || score > previous)
              existing['pending_score'] = score;
          }
        }
        return Scaffold(
          backgroundColor: const Color(0xFFF5F6FC),
          appBar: AppBar(
            title: const Text(
              'Your Learning DNA',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            backgroundColor: const Color(0xFFF5F6FC),
            elevation: 0,
          ),
          body: FutureBuilder<List<dynamic>>(
            future: mapping,
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const Center(
                  child: Text('Could not load recommendations.'),
                );
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final entries = snapshot.data!
                  .map(asMap)
                  .whereType<Map<String, dynamic>>()
                  .toList();
              return RefreshIndicator(
                onRefresh: () async {
                  final next = load();
                  setState(() => data = next);
                  await next;
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF5145CD), Color(0xFF8172E8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF5145CD).withOpacity(0.22),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  widget.subject == 'science'
                                      ? 'Your science journey'
                                      : 'Your maths journey',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Your quiz results reveal where a little practice can make a big difference.',
                            style: TextStyle(
                              color: Color(0xFFECEAFF),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              _DnaStat(
                                value: events.length.toString(),
                                label: 'Quizzes',
                              ),
                              const SizedBox(width: 12),
                              _DnaStat(
                                value: events
                                    .where((e) => scoreOf(e) < 3)
                                    .length
                                    .toString(),
                                label: 'Need practice',
                              ),
                              const SizedBox(width: 12),
                              _DnaStat(
                                value: events
                                    .where((e) => scoreOf(e) == 5)
                                    .length
                                    .toString(),
                                label: 'Mastered',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_openingOnline) ...[
                      const SizedBox(height: 16),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      const Text('Finding practice in your classes...'),
                    ],
                    if (dna.offline || hasUnknownZero) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF6DF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: Color(0xFF9C6700),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                [
                                  if (dna.offline)
                                    'Showing saved results. Connect and pull down to refresh.',
                                  if (hasUnknownZero)
                                    'Some zero-score quizzes may be missing because the server did not report whether they were attempted.',
                                ].join('\n'),
                                style: const TextStyle(
                                  color: Color(0xFF75520D),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    const Text(
                      'Your quiz results',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF25264A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Choose a score to explore your progress',
                      style: TextStyle(color: Color(0xFF6C718B)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FilterChip(
                          label: const Text('All'),
                          selected: selectedScore == null,
                          onSelected: (_) =>
                              setState(() => selectedScore = null),
                        ),
                        for (final n in [0, 1, 2, 3, 4, 5])
                          if (events.any((e) => scoreOf(e) == n))
                            FilterChip(
                              label: Text('$n/5'),
                              selected: selectedScore == n,
                              onSelected: (_) =>
                                  setState(() => selectedScore = n),
                            ),
                      ],
                    ),
                    if (events.isEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.quiz_outlined,
                              size: 42,
                              color: Color(0xFF8172E8),
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Your journey starts here',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF25264A),
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'No quiz results are available. Complete a quiz and refresh the dashboard.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF6C718B),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final e in events.where(
                      (e) =>
                          selectedScore == null || scoreOf(e) == selectedScore,
                    ))
                      Builder(
                        builder: (context) {
                          final score = scoreOf(e);
                          final sourceIds = <int>{};
                          for (final entry in catalog.value?.entries ?? []) {
                            for (final activity in entry.activities) {
                              if ('${activity['id']}' ==
                                      '${e['activity_id']}' &&
                                  '${activity['zsl_class_id']}' ==
                                      widget.classId &&
                                  '${activity['subject_id']}' ==
                                      widget.subjectId) {
                                final id = localMappingId(activity);
                                if (id != null) sourceIds.add(id);
                              }
                            }
                          }
                          var matches = entries
                              .where(
                                (m) =>
                                    (sourceIds.contains(
                                      m['catalog_mapping_id'],
                                    ) ||
                                    asList(
                                      m['local_mapping_ids'],
                                    ).any(sourceIds.contains)),
                              )
                              .toList();
                          if (matches.isEmpty) {
                            matches = entries
                                .where(
                                  (m) =>
                                      sameName(m['name'], e['activity_name']) &&
                                      sameName(m['chapter'], e['chapter_name']),
                                )
                                .toList();
                          }
                          final recommendations =
                              score < 5 && matches.length == 1
                              ? asList(matches.single['recommendations'])
                              : const [];
                          final scoreColor = score < 3
                              ? const Color(0xFFCB6A33)
                              : score < 5
                              ? const Color(0xFF7161D3)
                              : const Color(0xFF16845D);
                          return Card(
                            margin: const EdgeInsets.only(top: 12),
                            elevation: 0,
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: Color(0xFFE9EAF4)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              leading: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: scoreColor.withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '$score/5',
                                  style: TextStyle(
                                    color: scoreColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              iconColor: const Color(0xFF5145CD),
                              collapsedIconColor: const Color(0xFF8B8EA4),
                              shape: const Border(),
                              collapsedShape: const Border(),
                              title: Text(
                                '${e['activity_name'] ?? 'Quiz'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF25264A),
                                ),
                              ),
                              subtitle: Text(
                                '${e['chapter_name'] ?? ''}${e['provisional'] == true
                                    ? ' · Offline result, awaiting confirmation'
                                    : e['pending_score'] != null
                                    ? ' · Offline score ${e['pending_score']}/5, awaiting confirmation'
                                    : ''}',
                              ),
                              childrenPadding: const EdgeInsets.all(16),
                              children: [
                                Text(
                                  score == 5
                                      ? 'Great progress!'
                                      : score < 3
                                      ? 'These activities may help you build your skills.'
                                      : 'Nearly there! Try these activities for more practice.',
                                ),
                                if (score < 5 && recommendations.isEmpty)
                                  const Text(
                                    'No verified practice mapping is available for this activity.',
                                  ),
                                for (final raw in recommendations)
                                  Builder(
                                    builder: (context) {
                                      final r = asMap(raw) ?? {};
                                      final matches = <Map<String, dynamic>>[];
                                      for (final entry
                                          in catalog.value?.entries ?? []) {
                                        if ('${entry.pack['class_level']}' !=
                                            '${r['grade']}')
                                          continue;
                                        for (final activity
                                            in entry.activities) {
                                          if ((activity['zone'] ??
                                                  localActivityZone(
                                                    activity,
                                                  )) !=
                                              widget.subject)
                                            continue;
                                          final expectedId =
                                              r['catalog_mapping_id'];
                                          if (expectedId != null &&
                                              (localMappingId(activity) ==
                                                      expectedId ||
                                                  asList(
                                                    r['local_mapping_ids'],
                                                  ).contains(
                                                    localMappingId(activity),
                                                  ))) {
                                            matches.add(activity);
                                          }
                                        }
                                      }
                                      final activity = matches.length == 1
                                          ? matches.single
                                          : null;
                                      return Container(
                                        margin: const EdgeInsets.only(top: 10),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF7F7FC),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: ListTile(
                                          leading: const CircleAvatar(
                                            backgroundColor: Color(0xFFECE9FF),
                                            child: Icon(
                                              Icons.play_arrow_rounded,
                                              color: Color(0xFF5145CD),
                                            ),
                                          ),
                                          title: Text('${r['name']}'),
                                          subtitle: Text(
                                            'Class ${r['grade']} · ${r['chapter']}',
                                          ),
                                          trailing: activity == null
                                              ? (r['catalog_mapping_id'] == null
                                                    ? const Text('Unavailable')
                                                    : TextButton(
                                                        onPressed:
                                                            _openingOnline
                                                            ? null
                                                            : () => _openOnline(
                                                                r,
                                                              ),
                                                        child: const Text(
                                                          'Open online',
                                                        ),
                                                      ))
                                              : TextButton(
                                                  child: const Text('Practice'),
                                                  onPressed: () {
                                                    Navigator.of(context).push(
                                                      MaterialPageRoute<void>(
                                                        builder: (_) => Scaffold(
                                                          appBar: AppBar(
                                                            title: Text(
                                                              '${r['name']}',
                                                            ),
                                                          ),
                                                          body: OfflineActivityEntry(
                                                            activityContext: {
                                                              'returnToPrevious':
                                                                  true,
                                                              'classId':
                                                                  activity['zsl_class_id'],
                                                              'subjectId':
                                                                  activity['subject_id'],
                                                              'chapterId':
                                                                  activity['chapter_id'],
                                                              'activityId':
                                                                  activity['id'],
                                                            },
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _DnaData {
  const _DnaData(this.performance, this.attempts, this.offline);
  final Map<String, dynamic> performance;
  final List<Map<String, dynamic>> attempts;
  final bool offline;
}

class _DnaStat extends StatelessWidget {
  const _DnaStat({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFECEAFF), fontSize: 11),
          ),
        ],
      ),
    ),
  );
}
