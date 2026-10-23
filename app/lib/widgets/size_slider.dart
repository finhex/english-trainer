import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'chosen_size.dart';

/// A size: typed in per cent, or moved in steps on a slider or with the
/// smaller and larger "A" either side. It is drawn at the text size, as
/// everything is: kept at its own, its "A"s and per cent were the smallest
/// text on the screen at 200%. Nothing moves under the finger while it is
/// held - the size is taken when the slider is let go.
///
/// Any other amount in per cent is chosen the same way - the speech volume,
/// slid or typed, with a button of its own beside the slider in place of
/// the "A"s ([action]).
class SizeSlider extends StatefulWidget {
  final double value, min, max, step;
  final ValueChanged<double> onChanged;

  /// A button between the slider and the per cent, in place of the smaller
  /// and the larger "A": the speech volume's speaker, to hear it at the
  /// volume chosen - and only then, not as it is moved.
  final Widget? action;

  /// What its parts' keys begin with: "size-smaller", "size-typed".
  final String name;
  const SizeSlider(
      {super.key,
      required this.value,
      required this.min,
      required this.max,
      required this.step,
      required this.onChanged,
      this.action,
      this.name = 'size'});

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
    // an "A" as large as the text makes it, as far as the app's icons grow
    // (atIconSize): at 300% it was the text's own size, its button the
    // tallest thing in the row, and the button's "+" came up over it
    Widget a(double size) => Text('A',
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: atIconSize(context, size), height: 1));
    final smaller = IconButton(
      key: ValueKey('${widget.name}-smaller'),
      tooltip: '−',
      onPressed: v > widget.min + 1e-6
          ? () => widget.onChanged(_stepped(v, -1))
          : null,
      icon: a(13),
    );
    final larger = IconButton(
      key: ValueKey('${widget.name}-larger'),
      tooltip: '+',
      onPressed:
          v < widget.max - 1e-6 ? () => widget.onChanged(_stepped(v, 1)) : null,
      icon: a(22),
    );
    final slider = Slider(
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
    );
    // as wide as three figures and the per cent sign are at the text size
    final typedWidth = atTextSize(context, 50) + 32;
    final typed = SizedBox(
      width: typedWidth,
      child: TextField(
        key: ValueKey('${widget.name}-typed'),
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
    );
    final action = widget.action;
    return LayoutBuilder(builder: (context, box) {
      // the "A"s and the per cent beside the slider while it keeps room to
      // move in; a large text on a phone left it none, and it has a line of
      // its own above them
      final button = (IconTheme.of(context).size ?? 24) + 16;
      final buttons = action == null ? 2 : 1;
      if (box.maxWidth - buttons * button - typedWidth >= 160) {
        return Row(children: [
          if (action == null) smaller,
          Expanded(child: slider),
          action ?? larger,
          // the larger "A" and the per cent not touching
          const SizedBox(width: 8),
          typed,
        ]);
      }
      return Column(mainAxisSize: MainAxisSize.min, children: [
        slider,
        Row(
          mainAxisAlignment: action == null
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.end,
          children: action == null
              ? [smaller, typed, larger]
              : [action, const SizedBox(width: 8), typed],
        ),
      ]);
    });
  }
}
