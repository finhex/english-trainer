import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// A long list's scrollbar on every platform (phones & desktop):
/// paints with [RawScrollbar] and pairs it with a dedicated 32px touch/mouse
/// drag rail inset cleanly from the right edge and above the bottom navigation
/// gesture zone so grabbing and dragging stays effortless even at the very end
/// of huge lists (18,000+ words in "All words").
class SideScrollbar extends StatefulWidget {
  final ScrollController controller;
  final Widget child; // the list, scrolled by [controller]
  const SideScrollbar(
      {super.key, required this.controller, required this.child});

  @override
  State<SideScrollbar> createState() => _SideScrollbarState();
}

class _SideScrollbarState extends State<SideScrollbar> {
  static const double _minThumb = 40.0;
  static const double _mainMargin = 0.0;
  static const double _topPad = 0.0;
  static const double _railWidth = 22.0;

  bool _scrollable = false;
  bool _dragging = false;
  bool _hovering = false;
  bool _metricsQueued = false;
  double _grabOffset = _minThumb / 2;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_checkScrollable);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkScrollable());
  }

  @override
  void didUpdateWidget(SideScrollbar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_checkScrollable);
      widget.controller.addListener(_checkScrollable);
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkScrollable());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkScrollable);
    super.dispose();
  }

  ScrollPosition? get _pos {
    if (!widget.controller.hasClients ||
        widget.controller.positions.length != 1) {
      return null;
    }
    final p = widget.controller.position;
    return p.hasContentDimensions ? p : null;
  }

  void _checkScrollable() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_metricsQueued) {
        _metricsQueued = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _metricsQueued = false;
          _checkScrollable();
        });
      }
      return;
    }
    final p = _pos;
    final canScroll = p != null && p.maxScrollExtent > 0.5;
    if (canScroll != _scrollable) {
      setState(() => _scrollable = canScroll);
    }
  }

  (double thumbH, double thumbTop, double trackSpan) _thumbGeometry(
      double railHeight, ScrollPosition pos) {
    final trackH = (railHeight - _mainMargin * 2).clamp(1.0, railHeight);
    final total = pos.viewportDimension + pos.maxScrollExtent;
    final viewFrac = total > 0 ? (pos.viewportDimension / total) : 1.0;
    final thumbH = (trackH * viewFrac).clamp(_minThumb, trackH);
    final span = (trackH - thumbH).clamp(0.0, trackH);
    final frac = pos.maxScrollExtent > 0
        ? (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0)
        : 0.0;
    final thumbTop = _mainMargin + span * frac;
    return (thumbH, thumbTop, span);
  }

  void _jumpUsingThumbTop(double thumbTop, double trackSpan, ScrollPosition pos) {
    if (trackSpan <= 0 || pos.maxScrollExtent <= 0) return;
    final frac = ((thumbTop - _mainMargin) / trackSpan).clamp(0.0, 1.0);
    widget.controller.jumpTo(frac * pos.maxScrollExtent);
  }

  void _onDragStart(DragStartDetails d, double railHeight) {
    final pos = _pos;
    if (pos == null || pos.maxScrollExtent <= 0) return;
    final (thumbH, thumbTop, span) = _thumbGeometry(railHeight, pos);
    final y = d.localPosition.dy;
    // Generous +/- 28px vertical forgiveness around the thumb so grabbing at
    // the very bottom with a fingertip responds immediately without jumping.
    if (y >= thumbTop - 28 && y <= thumbTop + thumbH + 28) {
      _grabOffset = (y - thumbTop).clamp(0.0, thumbH);
    } else {
      _grabOffset = thumbH / 2;
      _jumpUsingThumbTop(y - _grabOffset, span, pos);
    }
    HapticFeedback.selectionClick();
    setState(() => _dragging = true);
  }

  void _onDragUpdate(DragUpdateDetails d, double railHeight) {
    final pos = _pos;
    if (pos == null || pos.maxScrollExtent <= 0) return;
    final (_, _, span) = _thumbGeometry(railHeight, pos);
    _jumpUsingThumbTop(d.localPosition.dy - _grabOffset, span, pos);
  }

  void _onDragEnd() {
    if (_dragging && mounted) {
      setState(() => _dragging = false);
    }
  }

  void _onTapDown(TapDownDetails d, double railHeight) {
    final pos = _pos;
    if (pos == null || pos.maxScrollExtent <= 0) return;
    final (thumbH, _, span) = _thumbGeometry(railHeight, pos);
    _jumpUsingThumbTop(d.localPosition.dy - thumbH / 2, span, pos);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final active = _dragging || _hovering;

    final thumbColor =
        scheme.onSurface.withValues(alpha: active ? 0.55 : 0.35);

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _checkScrollable();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (_) {
          _checkScrollable();
          return false;
        },
        child: Stack(
          children: [
            RawScrollbar(
              controller: widget.controller,
              thumbVisibility: true,
              trackVisibility: false,
              interactive: false,
              thickness: 8,
              minThumbLength: _minThumb,
              minOverscrollLength: 32,
              mainAxisMargin: _mainMargin,
              crossAxisMargin: 0,
              padding: EdgeInsets.only(top: _topPad, bottom: bottomPad),
              radius: const Radius.circular(4),
              thumbColor: thumbColor,
              child: ScrollConfiguration(
                behavior:
                    ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: widget.child,
              ),
            ),
            if (_scrollable)
              Positioned(
                top: _topPad,
                bottom: bottomPad,
                right: 0,
                width: _railWidth,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final h = box.maxHeight;
                    if (h < _minThumb + _mainMargin * 2) {
                      return const SizedBox.shrink();
                    }
                    return MouseRegion(
                      onEnter: (_) => setState(() => _hovering = true),
                      onExit: (_) => setState(() => _hovering = false),
                      cursor: _dragging
                          ? SystemMouseCursors.grabbing
                          : SystemMouseCursors.grab,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => _onTapDown(d, h),
                        onVerticalDragStart: (d) => _onDragStart(d, h),
                        onVerticalDragUpdate: (d) => _onDragUpdate(d, h),
                        onVerticalDragEnd: (_) => _onDragEnd(),
                        onVerticalDragCancel: _onDragEnd,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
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
