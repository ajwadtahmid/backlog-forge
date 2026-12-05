import 'package:material_ui/material_ui.dart';
import '../models/play_style.dart';

/// Daily budgets offered during first-run setup; 0 means "not set". The Stats
/// tab has a finer slider for anyone who wants another value.
const kSetupBudgets = [0.0, 1.0, 2.0, 3.0, 4.0];

String _playStyleHint(PlayStyle s) => switch (s) {
      PlayStyle.essential => 'The main story only',
      PlayStyle.extended => 'The main story plus side content',
      PlayStyle.completionist => 'Everything, to 100%',
    };

String budgetLabel(double hours) {
  if (hours == 0) return 'Not set';
  final whole = hours == hours.roundToDouble();
  return '${hours.toStringAsFixed(whole ? 0 : 1)} h';
}

/// The page shown after sign-in, before the library: the two settings that
/// decide when a game counts as finished and how long the backlog will take.
/// Both start on a value, so Continue alone is a valid answer.
class SetupStep extends StatefulWidget {
  const SetupStep({
    super.key,
    required this.initialStyle,
    required this.initialBudget,
    required this.busy,
    required this.onContinue,
    required this.onBack,
  });

  final PlayStyle initialStyle;
  final double initialBudget;
  final bool busy;
  final void Function(PlayStyle style, double budget) onContinue;
  final VoidCallback onBack;

  @override
  State<SetupStep> createState() => _SetupStepState();
}

class _SetupStepState extends State<SetupStep> {
  late PlayStyle _style = widget.initialStyle;
  late double _budget = widget.initialBudget;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    // A budget saved from an earlier install may not be one of the chips.
    final budgets = {...kSetupBudgets, _budget}.toList()..sort();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Set your pace',
                      textAlign: TextAlign.center,
                      style: tt.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    'Two choices shape every estimate. You can change both '
                    'later in Settings and Stats.',
                    textAlign: TextAlign.center,
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
                  Text('Playstyle', style: tt.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    'A game is finished once your playtime reaches this '
                    'HowLongToBeat time.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in PlayStyle.values)
                        ChoiceChip(
                          label: Text(s.label),
                          selected: _style == s,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _style = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(_playStyleHint(_style),
                      style:
                          tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 28),
                  Text('Daily budget', style: tt.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    'Hours a day you can play. It turns your backlog into a '
                    'date. Leave it unset to skip that.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in budgets)
                        ChoiceChip(
                          label: Text(budgetLabel(b)),
                          selected: _budget == b,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _budget = b),
                        ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  FilledButton(
                    onPressed:
                        widget.busy ? null : () => widget.onContinue(_style, _budget),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: Text(widget.busy ? 'Starting…' : 'Continue'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: widget.busy ? null : widget.onBack,
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
