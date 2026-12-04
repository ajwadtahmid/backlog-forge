import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/util/search_match.dart';

void main() {
  group('search matching', () {
    test('finds substrings regardless of case', () {
      expect(GameNameMatcher('witcher').matches('The Witcher 3: Wild Hunt'), isTrue);
      expect(GameNameMatcher('dark').matches('The Witcher 3: Wild Hunt'), isFalse);
    });

    test('ignores punctuation when the plain match fails', () {
      expect(GameNameMatcher('witcher3').matches('The Witcher 3: Wild Hunt'), isTrue);
      expect(GameNameMatcher('garrys').matches("Garry's Mod"), isTrue);
    });

    test('a query of only punctuation does not match everything', () {
      expect(GameNameMatcher('!!').matches('Portal 2'), isFalse);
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
