import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/util/search_match.dart';

void main() {
  group('search matching', () {
    test('finds substrings regardless of case', () {
      expect(matchesGameName('The Witcher 3: Wild Hunt', 'witcher'), isTrue);
      expect(matchesGameName('The Witcher 3: Wild Hunt', 'dark'), isFalse);
    });

    test('ignores punctuation when the plain match fails', () {
      expect(matchesGameName('The Witcher 3: Wild Hunt', 'witcher3'), isTrue);
      expect(matchesGameName("Garry's Mod", 'garrys'), isTrue);
    });

    test('a query of only punctuation does not match everything', () {
      expect(matchesGameName('Portal 2', '!!'), isFalse);
    });

    test('one matcher can be reused across many names', () {
      final m = GameNameMatcher('witcher3');
      final hits = [
        'The Witcher 3',
        'Portal',
        'Witcher 3 GOTY',
      ].where(m.matches).toList();
      expect(hits, ['The Witcher 3', 'Witcher 3 GOTY']);
    });
  });
}
