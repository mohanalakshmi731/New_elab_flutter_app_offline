import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final file in ['activity_mapping.json', 'science_mapping.json']) {
    test('$file references resolve to the same class and activity', () async {
      final entries =
          (jsonDecode(await File('assets/learning_dna/$file').readAsString())
                  as List)
              .cast<Map<String, dynamic>>();
      final ids = <String>{};
      for (final entry in entries) {
        final id = entry['catalog_mapping_id'];
        if (id != null) expect(ids.add('${entry['grade']}:$id'), isTrue);
        for (final raw in entry['recommendations'] as List) {
          final item = Map<String, dynamic>.from(raw as Map);
          expect((item['grade'] as num) < (entry['grade'] as num), isTrue);
          if (item['catalog_mapping_id'] != null) {
            expect(
              entries.where(
                (candidate) =>
                    candidate['grade'] == item['grade'] &&
                    candidate['chapter'] == item['chapter'] &&
                    candidate['name'] == item['name'] &&
                    candidate['catalog_mapping_id'] ==
                        item['catalog_mapping_id'],
              ),
              hasLength(1),
            );
          }
        }
      }
    });
  }
}
