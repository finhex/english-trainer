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
  // where the slider is while it is held: the size it shows is taken when
  // it is let go, not at every step on the way (each one laid the whole app
  // out again under the finger)
  double? _held;

  static String _percent(double v) => '${(v * 100).round()}';

  /// [v] one step up ([by] 1) or down (-1), to a step of the scale. Divided
  /// as it came, 1.20 / 0.05 was 23.999..., floored to 23 - the size it
  /// already was - and the larger "A" did nothing at 115%.
  double _stepped(double v, int by) {
    final s = widget.step;
    final at = by > 0 ? (v / s + 1e-6).floor() : (v / s - 1e-6).ceil();
    final next = ((at + by) * s).clamp(widget.min, widget.max).toDouble();
    return double.parse(next.toStringAsFixed(2));
  }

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
    if (!_focus.hasFocus && _held == null) {
      _typed.text = _percent(widget.value);
    }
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
    final shown = _held ?? v;
    return MediaQuery.withNoTextScaling(
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('size-smaller'),
            tooltip: '−',
            onPressed: v > widget.min + 1e-6
                ? () => widget.onChanged(_stepped(v, -1))
                : null,
            icon: const Text('A', style: TextStyle(fontSize: 13)),
          ),
          Expanded(
            child: Slider(
              value: shown,
              min: widget.min,
              max: widget.max,
              divisions: ((widget.max - widget.min) / widget.step).round(),
              label: '${_percent(shown)}%',
              // the thumb and the per cent follow the finger; the size is
              // taken when it lets go (a tap and the arrow keys end at once)
              onChanged: (x) => setState(() {
                _held = x;
                _typed.text = _percent(x);
              }),
              onChangeEnd: (x) {
                setState(() => _held = null);
                widget.onChanged(double.parse(x.toStringAsFixed(2)));
              },
            ),
          ),
          IconButton(
            key: const ValueKey('size-larger'),
            tooltip: '+',
            onPressed: v < widget.max - 1e-6
                ? () => widget.onChanged(_stepped(v, 1))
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
