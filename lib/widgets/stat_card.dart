import 'package:material_ui/material_ui.dart';
import '../theme.dart';

class CompletionGradeCard extends StatelessWidget {
  const CompletionGradeCard({
    super.key,
    required this.percent,
    required this.grade,
  });
  final double percent;
  final String grade;

  /// Shared color logic — also used by [_HeroCard] in stats_tab.dart.
  static Color gradeColor(String grade, ColorScheme cs) {
    if (grade.startsWith('A')) return kColorPlaying;
    if (grade.startsWith('B')) return kColorGradeB;
    if (grade.startsWith('C')) return kColorProgressMid;
    if (grade == 'D-') return cs.error;
    return kColorGradeD;
  }

  /// The grade letter's own colour: the accent colours are tuned for the dark
  /// theme, so on a light surface the letter uses a darker shade of the same
  /// hue to stay readable.
  static Color gradeTextColor(String grade, ColorScheme cs) {
    final c = gradeColor(grade, cs);
    return cs.brightness == Brightness.light
        ? Color.lerp(c, const Color(0xFF000000), 0.5)!
        : c;
  }

  Color _color(ColorScheme cs) => gradeTextColor(grade, cs);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = _color(cs);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.workspace_premium, size: 22, color: cs.primary),
            const SizedBox(height: 6),
            Text(
              grade,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${percent.toStringAsFixed(1)}% · Library Completed',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
