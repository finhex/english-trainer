import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import '../strings.dart';
import 'copyable.dart';
import 'side_scrollbar.dart';

class MultiSelectExercise extends StatefulWidget {
  final PracticeItem item;
  final String lang;
  final void Function(bool correct, String given) onResult;

  const MultiSelectExercise({
    super.key,
    required this.item,
    required this.lang,
    required this.onResult,
  });

  @override
  State<MultiSelectExercise> createState() => _MultiSelectExerciseState();
}

class _MultiSelectExerciseState extends State<MultiSelectExercise> {
  late final List<String> _options;
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    final set = <String>{
      if (widget.item.options.isNotEmpty) ...widget.item.options,
      ...widget.item.expectedAnswers,
      ...widget.item.distractors,
    }.where((s) => s.trim().isNotEmpty).toList();
    set.shuffle(math.Random(
        widget.item.prompt.hashCode ^ widget.item.displayAnswer.hashCode));
    _options = set;
  }

  String _badgeFor(int index) {
    if (index < 26) {
      return String.fromCharCode('A'.codeUnitAt(0) + index);
    }
    return '${index + 1}';
  }

  void _toggle(String opt) {
    setState(() {
      if (_selected.contains(opt)) {
        _selected.remove(opt);
      } else {
        _selected.add(opt);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final expectedNorm =
        widget.item.expectedAnswers.map((e) => e.trim().toLowerCase()).toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SideScrolled(
            builder: (c) => SingleChildScrollView(
              controller: c,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(0, 0, 12, 64),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Copyable(
                        child: Text(
                          widget.item.promptFor(widget.lang),
                          style: theme.textTheme.titleMedium
                              ?.copyWith(height: 1.45),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      tr(widget.lang, 'select_all_correct'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _options.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final opt = _options[i];
                        final isSelected = _selected.contains(opt);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              backgroundColor: isSelected
                                  ? scheme.primaryContainer
                                      .withValues(alpha: 0.45)
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              side: BorderSide(
                                width: isSelected ? 2 : 1,
                                color: isSelected
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                            onPressed: () => _toggle(opt),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${_badgeFor(i)}.  ',
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                            color: isSelected
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        TextSpan(
                                          text: opt,
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                            color: scheme.onSurface,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : null,
                                          ),
                                        ),
                                      ],
                                    ),
                                    softWrap: true,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  isSelected
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  color: isSelected
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        const SizedBox(height: 12),
        SafeArea(
          top: false,
          bottom: true,
          minimum: const EdgeInsets.only(bottom: 4),
          child: FilledButton(
            onPressed: _selected.isEmpty
                ? null
                : () {
                    final pickedOrdered = [
                      for (final o in _options)
                        if (_selected.contains(o)) o,
                    ];
                    final pickedNorm = pickedOrdered
                        .map((e) => e.trim().toLowerCase())
                        .toSet();
                    final ok = pickedNorm.length == expectedNorm.length &&
                        pickedNorm.containsAll(expectedNorm);
                    widget.onResult(ok, pickedOrdered.join(', '));
                  },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr(widget.lang, 'check')),
            ),
          ),
        ),
      ],
    );
  }
}
