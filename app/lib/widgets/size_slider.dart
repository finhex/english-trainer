import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A size: typed in per cent, or moved in steps on a slider or with the
/// smaller and larger "A" either side. The control itself keeps one size
/// whatever the text size is, so it stays under the finger while that
/// changes.
class SizeSlider extends StatefulWidget {
  final double value, min, max, step;
  final ValueChanged<double> onChanged;
  const SizeSlider(
      {super.key,
      required this.value,
      required this.min,
      required this.max,
      required this.step,
      required this.onChanged});

  @override
  State<SizeSlider> createState() => _SizeSliderState();
}

class _SizeSliderState extends State<SizeSlider> {
  late final _typed = TextEditingController(text: _percent(widget.value));
  final _focus = FocusNode();

  static String _percent(double v) => '${(v * 100).round()}';

  @override
  void initState() {
    super.initState();
    // a size typed and then left (the field tapped away from) is taken too
    _focus.addListener(() {
      if (!_focus.hasFocus) _take();
    });
  }

  @override
  void didUpdateWidget(SizeSlider old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _typed.text = _percent(widget.value);
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The typed per cent, within the range; anything else puts back the size.
  void _take() {
    final n = double.tryParse(_typed.text.trim());
    if (n != null) {
      final v = (n / 100).clamp(widget.min, widget.max).toDouble();
      widget.onChanged(v);
      _typed.text = _percent(v);
    } else {
      _typed.text = _percent(widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value.clamp(widget.min, widget.max).toDouble();
    final step = widget.step;
    return MediaQuery.withNoTextScaling(
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('size-smaller'),
            tooltip: '−',
            onPressed: v > widget.min + 1e-6
                ? () => widget.onChanged(
                    ((v - step) / step).ceil() * step) // to the step below
                : null,
            icon: const Text('A', style: TextStyle(fontSize: 13)),
          ),
          Expanded(
            child: Slider(
              value: v,
              min: widget.min,
              max: widget.max,
              divisions: ((widget.max - widget.min) / step).round(),
              label: '${_percent(v)}%',
              onChanged: widget.onChanged,
            ),
          ),
          IconButton(
            key: const ValueKey('size-larger'),
            tooltip: '+',
            onPressed: v < widget.max - 1e-6
                ? () => widget.onChanged(
                    ((v + step) / step).floor() * step) // to the step above
                : null,
            icon: const Text('A', style: TextStyle(fontSize: 22)),
          ),
          SizedBox(
            width: 82,
            child: TextField(
              key: const ValueKey('size-typed'),
              controller: _typed,
              focusNode: _focus,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.end,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: const InputDecoration(
                isDense: true,
                suffixText: '%',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _take(),
            ),
          ),
        ],
      ),
    );
  }
}
