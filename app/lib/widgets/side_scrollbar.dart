import 'package:flutter/material.dart';

/// A long list's scrollbar on every platform: always showing, and held and
/// dragged to move through the list - on a phone too, where Flutter shows
/// none (a finger gets a target the size of a fingertip). It takes the place
/// of the one a desktop adds by itself, so the list still has one.
class SideScrollbar extends StatelessWidget {
  final ScrollController controller;
  final Widget child; // the list, scrolled by [controller]
  const SideScrollbar(
      {super.key, required this.controller, required this.child});

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        thickness: 8,
        radius: const Radius.circular(4),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: child,
        ),
      );
}

/// A [SideScrollbar] with a controller of its own, for a screen that keeps
/// none: [builder] makes the list with the controller it is given.
class SideScrolled extends StatefulWidget {
  final Widget Function(ScrollController controller) builder;
  const SideScrolled({super.key, required this.builder});

  @override
  State<SideScrolled> createState() => _SideScrolledState();
}

class _SideScrolledState extends State<SideScrolled> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SideScrollbar(
      controller: _controller, child: widget.builder(_controller));
}
