import 'package:flutter/material.dart';

/// A spinner with a short line under it saying what is loading - "Loading
/// the book…", "Loading the chapter…" - so a wait says what it is for. In a
/// place too small for it - a phone on its side, the text at 300% - it is
/// drawn smaller, whole.
class Loading extends StatelessWidget {
  final String text;
  const Loading(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              if (text.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(text,
                    style: TextStyle(
                        fontSize: 13, color: Theme.of(context).hintColor)),
              ],
            ],
          ),
        ),
      );
}
