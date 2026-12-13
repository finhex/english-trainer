import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import '../strings.dart';
import 'copyable.dart';
import 'side_scrollbar.dart';

class MultipleChoiceExercise extends StatefulWidget {
  final PracticeItem item;
  final String lang;
  final void Function(bool correct, String given) onResult;

  const MultipleChoiceExercise({
    super.key,
    required this.item,
    required this.lang,
    required this.onResult,
  });

  @override
  State<MultipleChoiceExercise> createState() => _MultipleChoiceExerciseState();
}

class _MultipleChoiceExerciseState extends State<MultipleChoiceExercise> {
  late final List<String> _options;
  String? _selected;

  @override
  void initState() {
    super.initState();
    final set = <String>{
      if (widget.item.options.isNotEmpty) ...widget.item.options,
      widget.item.answer,
      ...widget.item.distractors,
    }.where((s) => s.trim().isNotEmpty).toList();
    set.shuffle(math.Random(widget.item.prompt.hashCode ^ widget.item.answer.hashCode));
    _options = set;
  }

  String _badgeFor(int index) {
    if (index < 26) {
      return String.fromCharCode('A'.codeUnitAt(0) + index);
    }
    return '${index + 1}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                          style: theme.textTheme.titleMedium?.copyWith(height: 1.45),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < _options.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final opt = _options[i];
                        final isSelected = _selected == opt;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              backgroundColor: isSelected
                                  ? scheme.primaryContainer.withValues(alpha: 0.45)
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
                            onPressed: () => setState(() => _selected = opt),
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${_badgeFor(i)}.  ',
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: isSelected
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  TextSpan(
                                    text: opt,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: scheme.onSurface,
                                      fontWeight:
                                          isSelected ? FontWeight.w600 : null,
                                    ),
                                  ),
                                ],
                              ),
                              softWrap: true,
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
            onPressed: _selected == null
                ? null
                : () {
                    final ok = _selected!.trim().toLowerCase() ==
                        widget.item.answer.trim().toLowerCase();
                    widget.onResult(ok, _selected!);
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
