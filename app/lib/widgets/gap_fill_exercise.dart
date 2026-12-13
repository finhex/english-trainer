import 'dart:math';
import 'package:flutter/material.dart';
import '../models.dart';
import '../strings.dart';
import 'side_scrollbar.dart';

/// Choose the missing word(s) or part(s) of speech. Supports both single-answer
/// and multi-select items (`item.isMultiSelect`).
class GapFillExercise extends StatefulWidget {
  final PracticeItem item;
  final String pos; // word_type: the part of speech to select (localized)
  final String lang;
  final void Function(bool correct, String given) onResult;
  const GapFillExercise(
      {super.key,
      required this.item,
      this.pos = '',
      this.lang = 'en',
      required this.onResult});

  @override
  State<GapFillExercise> createState() => _GapFillExerciseState();
}

class _GapFillExerciseState extends State<GapFillExercise> {
  late final List<String> _options;
  String? _selected;
  final Set<String> _selectedMulti = <String>{};

  @override
  void initState() {
    super.initState();
    final unique = <String>{
      ...widget.item.expectedAnswers,
      ...widget.item.options,
      ...widget.item.distractors,
    }.where((s) => s.trim().isNotEmpty).toList();
    unique.shuffle(Random());
    _options = unique;
  }

  @override
  Widget build(BuildContext context) {
    final multi = widget.item.isMultiSelect;
    final scheme = Theme.of(context).colorScheme;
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
                        if (widget.item.type == 'word_type') ...[
                          Text(
                              multi
                                  ? '${tr(widget.lang, 'select_all_of_type')} ${widget.pos}'
                                  : '${tr(widget.lang, 'select_the')} ${widget.pos}',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Text(
                              multi
                                  ? tr(widget.lang, 'select_all_correct')
                                  : '${tr(widget.lang, 'which_is_a')} ${widget.pos}?',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                      color: multi
                                          ? scheme.primary
                                          : Theme.of(context).hintColor,
                                      fontWeight:
                                          multi ? FontWeight.w600 : null)),
                          const SizedBox(height: 28),
                        ] else ...[
                          Text(tr(widget.lang, 'fill_in_gap'),
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 20),
                          Text(widget.item.promptFor(widget.lang),
                              style: Theme.of(context).textTheme.headlineSmall),
                          if (multi) ...[
                            const SizedBox(height: 8),
                            Text(
                              tr(widget.lang, 'select_all_correct'),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 28),
                        ],
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final o in _options)
                              ChoiceChip(
                                label: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                  child: Text(o,
                                      style: const TextStyle(fontSize: 16)),
                                ),
                                selected: multi
                                    ? _selectedMulti.contains(o)
                                    : _selected == o,
                                showCheckmark: multi,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: BorderSide(
                                    color: (multi
                                            ? _selectedMulti.contains(o)
                                            : _selected == o)
                                        ? scheme.primary
                                        : Theme.of(context).dividerColor,
                                    width: 2,
                                  ),
                                ),
                                onSelected: (_) => setState(() {
                                  if (multi) {
                                    if (_selectedMulti.contains(o)) {
                                      _selectedMulti.remove(o);
                                    } else {
                                      _selectedMulti.add(o);
                                    }
                                  } else {
                                    _selected = o;
                                  }
                                }),
                              ),
                          ],
                        ),
                      ],
                    ),
                  )),
        ),
        const Divider(height: 1),
        const SizedBox(height: 12),
        SafeArea(
          top: false,
          bottom: true,
          minimum: const EdgeInsets.only(bottom: 4),
          child: FilledButton(
            onPressed: (multi ? _selectedMulti.isEmpty : _selected == null)
                ? null
                : () {
                    if (multi) {
                      final pickedOrdered = [
                        for (final o in _options)
                          if (_selectedMulti.contains(o)) o,
                      ];
                      final pickedNorm = pickedOrdered
                          .map((e) => e.trim().toLowerCase())
                          .toSet();
                      final ok = pickedNorm.length == expectedNorm.length &&
                          pickedNorm.containsAll(expectedNorm);
                      widget.onResult(ok, pickedOrdered.join(', '));
                    } else {
                      final ok = _selected!.trim().toLowerCase() ==
                          widget.item.answer.trim().toLowerCase();
                      widget.onResult(ok, _selected ?? '');
                    }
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
