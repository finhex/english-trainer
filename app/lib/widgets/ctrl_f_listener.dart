import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Listens for Ctrl+F / Cmd+F at the HardwareKeyboard level so pressing Ctrl+F
/// works IMMEDIATELY after opening any screen, without needing to click inside
/// the screen first. Only fires when this route is the current (top) route.
class CtrlFScope extends StatefulWidget {
  final VoidCallback onCtrlF;
  final Widget child;

  const CtrlFScope({
    super.key,
    required this.onCtrlF,
    required this.child,
  });

  @override
  State<CtrlFScope> createState() => _CtrlFScopeState();
}

class _CtrlFScopeState extends State<CtrlFScope> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyF) return false;
    final pressed = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!pressed) return false;
    widget.onCtrlF();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
