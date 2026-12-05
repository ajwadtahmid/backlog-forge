import 'package:material_ui/material_ui.dart';

import '../../constants.dart';
import '../../util/number_format.dart';
import '../game_detail_widgets.dart';

/// Return type for [HltbDialog]. Carries the three nullable hour fields.
class HltbDialogResult {
  final double? essential, extended, completionist;
  const HltbDialogResult(this.essential, this.extended, this.completionist);
}

/// True when too little height is left for a normal dialog, typically a phone
/// held sideways with the keyboard open (about 130 dp above the keyboard).
bool isCompactDialog(BuildContext context) {
  final mq = MediaQuery.of(context);
  return mq.size.height - mq.viewInsets.bottom < 360;
}

/// One-row form for [isCompactDialog]: the fields on the left, Cancel and Save
/// on the right, no title. The title text moves into the field labels.
Widget _compactDialog(
  BuildContext context, {
  required Widget body,
  required VoidCallback onSave,
}) {
  return Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: body),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 4),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FilledButton(onPressed: onSave, child: const Text('Save')),
          ),
        ],
      ),
    ),
  );
}

// ── Playtime dialog ───────────────────────────────────────────────────────────

/// Hours for a text field: up to two decimals, trailing zeros dropped.
String _hoursText(double? hours) {
  if (hours == null) return '';
  final t = hours.toStringAsFixed(2);
  return t.contains('.') ? t.replaceFirst(RegExp(r'\.?0+$'), '') : t;
}

class PlaytimeDialog extends StatefulWidget {
  const PlaytimeDialog({
    super.key,
    required this.initialHours,
    required this.isSteamGame,
  });
  final double initialHours;
  final bool isSteamGame;

  @override
  State<PlaytimeDialog> createState() => _PlaytimeDialogState();
}

class _PlaytimeDialogState extends State<PlaytimeDialog> {
  late final TextEditingController _ctrl;
  late final String _initialText;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialText = _hoursText(widget.initialHours);
    _ctrl = TextEditingController(text: _initialText);
    // Start with the whole value selected so typing replaces it instead of
    // appending to "0.0".
    _ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _ctrl.text.length,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    // Unchanged text keeps the exact stored value (the field shows fewer
    // decimals than minutes can hold).
    if (_ctrl.text == _initialText) {
      Navigator.pop(context, widget.initialHours);
      return;
    }
    final hours = parseDecimal(_ctrl.text);
    if (hours == null || !hours.isFinite || hours < 0) {
      setState(() => _error = 'Enter a valid number (e.g. 12.5)');
      return;
    }
    if (hours * 60 > AppConstants.kMaxPlaytimeMinutes) {
      setState(
        () => _error =
            'That is more than ${AppConstants.kMaxPlaytimeMinutes ~/ 60} hours',
      );
      return;
    }
    Navigator.pop(context, hours);
  }

  Widget _field({required String label}) => TextField(
    controller: _ctrl,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    autofocus: true,
    onChanged: (_) => setState(() => _error = null),
    decoration: InputDecoration(
      labelText: label,
      suffixText: 'h',
      border: const OutlineInputBorder(),
      isDense: true,
      errorText: _error,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (isCompactDialog(context)) {
      return _compactDialog(
        context,
        body: _field(label: 'Edit playtime (hours)'),
        onSave: _submit,
      );
    }
    return AlertDialog(
      scrollable: true,
      title: const Text('Edit Playtime'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'Hours played',
              suffixText: 'h',
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
          if (widget.isSteamGame) ...[
            const SizedBox(height: 8),
            Text(
              'Steam games will have this overwritten on next sync.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

// ── HLTB hours dialog ─────────────────────────────────────────────────────────

class HltbDialog extends StatefulWidget {
  const HltbDialog({
    super.key,
    this.essential,
    this.extended,
    this.completionist,
  });
  final double? essential, extended, completionist;

  @override
  State<HltbDialog> createState() => _HltbDialogState();
}

class _HltbDialogState extends State<HltbDialog> {
  late final TextEditingController _ess, _ext, _cmp;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ess = TextEditingController(text: _hoursText(widget.essential));
    _ext = TextEditingController(text: _hoursText(widget.extended));
    _cmp = TextEditingController(text: _hoursText(widget.completionist));
  }

  @override
  void dispose() {
    _ess.dispose();
    _ext.dispose();
    _cmp.dispose();
    super.dispose();
  }

  /// One field: blank clears it, unchanged text keeps the stored value, and
  /// anything else must be a sensible number of hours. Returns false (and
  /// sets the error) when it is not.
  bool _read(TextEditingController c, double? original, void Function(double?) out) {
    final text = c.text.trim();
    if (text.isEmpty) {
      out(null);
      return true;
    }
    if (text == _hoursText(original)) {
      out(original);
      return true;
    }
    final v = parseDecimal(text);
    if (v == null || !v.isFinite || v <= 0 || v > AppConstants.kMaxHltbHours) {
      setState(() => _error =
          'Enter hours above 0 and up to ${AppConstants.kMaxHltbHours.toStringAsFixed(0)} (e.g. 12.5), or leave a field blank to clear it.');
      return false;
    }
    out(v);
    return true;
  }

  void _submit() {
    double? ess, ext, cmp;
    if (_read(_ess, widget.essential, (v) => ess = v) &&
        _read(_ext, widget.extended, (v) => ext = v) &&
        _read(_cmp, widget.completionist, (v) => cmp = v)) {
      Navigator.pop(context, HltbDialogResult(ess, ext, cmp));
    }
  }

  Widget _errorText(BuildContext context) => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error)),
        );

  @override
  Widget build(BuildContext context) {
    if (isCompactDialog(context)) {
      return _compactDialog(
        context,
        onSave: _submit,
        body: Column(mainAxisSize: MainAxisSize.min, children: [Row(
          children: [
            Expanded(
              child: HoursField(controller: _ess, label: 'Essential'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: HoursField(controller: _ext, label: 'Extended'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: HoursField(controller: _cmp, label: 'Completionist'),
            ),
          ],
        ), _errorText(context)]),
      );
    }
    return AlertDialog(
      scrollable: true,
      title: const Text('Edit Time to Beat'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (context) => Text(
              'Leave a field blank to clear it.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 12),
          HoursField(controller: _ess, label: 'Essential'),
          const SizedBox(height: 10),
          HoursField(controller: _ext, label: 'Extended'),
          const SizedBox(height: 10),
          HoursField(controller: _cmp, label: 'Completionist'),
          _errorText(context),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

// ── Notes dialog ──────────────────────────────────────────────────────────────

/// Shows the notes editing dialog and returns the saved text, or null if cancelled.
Future<String?> showNotesDialog(
  BuildContext context,
  String? currentNotes,
) =>
    showDialog<String?>(
      context: context,
      builder: (_) => _NotesDialog(initial: currentNotes ?? ''),
    );

/// Owns its controller, so it is disposed with the dialog and not while the
/// closing animation is still showing the field.
class _NotesDialog extends StatefulWidget {
  const _NotesDialog({required this.initial});
  final String initial;

  @override
  State<_NotesDialog> createState() => _NotesDialogState();
}

class _NotesDialogState extends State<_NotesDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext ctx) {
    void save() => Navigator.pop(ctx, _ctrl.text);
    if (isCompactDialog(ctx)) {
      return _compactDialog(
        ctx,
        onSave: save,
        body: TextField(
          controller: _ctrl,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: 'Notes',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );
    }
    return AlertDialog(
      scrollable: true,
      title: const Text('Notes'),
      content: TextField(
        controller: _ctrl,
        maxLines: 5,
        minLines: 3,
        decoration: const InputDecoration(
          hintText: 'Add personal notes…',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: save, child: const Text('Save')),
      ],
    );
  }
}
