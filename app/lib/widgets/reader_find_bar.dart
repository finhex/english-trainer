import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../locale_store.dart';
import '../strings.dart';

/// Compact, phone-friendly & text-scale-safe Ctrl+F bar with ONE close X,
/// proportional buttons and input, Prev/Next arrows, counter, and EN/RU/PL labels.
class ReaderFindBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final int matchCount;
  final int activeMatch; // 0-based index
  final VoidCallback onChanged;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onClose;

  const ReaderFindBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.matchCount,
    this.activeMatch = 0,
    required this.onChanged,
    this.onPrev,
    this.onNext,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = context.watch<LocaleStore>().lang;
    final hasQuery = controller.text.trim().isNotEmpty;
    final hasMatches = matchCount > 0;
    final shownIdx = hasMatches ? (activeMatch % matchCount) + 1 : 0;
    final rawScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final barScale = rawScale.clamp(1.0, 1.45);
    final iconSize = (22 * barScale).roundToDouble();
    final btnSize = (40 * barScale).roundToDouble();
    final width = MediaQuery.sizeOf(context).width;
    final useWrap = width < 380;

    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: true,
      textInputAction: TextInputAction.search,
      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
      decoration: InputDecoration(
        prefixIcon: Icon(Icons.search, size: iconSize - 2),
        prefixIconConstraints: BoxConstraints(
          minWidth: btnSize,
          minHeight: btnSize,
        ),
        hintText: tr3(
          lang,
          'Find in page...',
          'Поиск на странице...',
          'Znajdź na stronie...',
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onChanged: (_) => onChanged(),
      onSubmitted: (_) {
        if (hasMatches && onNext != null) onNext!();
      },
    );

    final controls = <Widget>[
      if (hasQuery)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '$shownIdx/$matchCount',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: hasMatches
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.error,
            ),
          ),
        ),
      IconButton(
        tooltip: tr3(
          lang,
          'Previous match (Shift+Enter)',
          'Предыдущее совпадение (Shift+Enter)',
          'Poprzednie dopasowanie (Shift+Enter)',
        ),
        icon: Icon(Icons.keyboard_arrow_up, size: iconSize),
        constraints: BoxConstraints(minWidth: btnSize, minHeight: btnSize),
        padding: EdgeInsets.zero,
        onPressed: hasMatches ? onPrev : null,
      ),
      IconButton(
        tooltip: tr3(
          lang,
          'Next match (Enter)',
          'Следующее совпадение (Enter)',
          'Następne dopasowanie (Enter)',
        ),
        icon: Icon(Icons.keyboard_arrow_down, size: iconSize),
        constraints: BoxConstraints(minWidth: btnSize, minHeight: btnSize),
        padding: EdgeInsets.zero,
        onPressed: hasMatches ? onNext : null,
      ),
      IconButton(
        tooltip: tr3(
          lang,
          'Close Find (Esc)',
          'Закрыть поиск (Esc)',
          'Zamknij wyszukiwanie (Esc)',
        ),
        icon: Icon(Icons.close, size: iconSize),
        constraints: BoxConstraints(minWidth: btnSize, minHeight: btnSize),
        padding: EdgeInsets.zero,
        onPressed: onClose,
      ),
    ];

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.45,
      child: Material(
        elevation: 2,
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): onClose,
              const SingleActivator(LogicalKeyboardKey.enter, shift: true): () {
                if (hasMatches && onPrev != null) onPrev!();
              },
            },
            child: useWrap
                ? Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 6,
                    children: [
                      SizedBox(width: double.infinity, child: field),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: controls,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: field,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ...controls,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
