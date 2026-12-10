import 'package:flutter/material.dart';

/// A bottom sheet with a fixed, draggable header and a scrollable body.
class SwipeDismissibleSheet extends StatefulWidget {
  const SwipeDismissibleSheet({
    super.key,
    required this.decoration,
    required this.header,
    required this.body,
    this.footer,
    this.expandBody = false,
  });

  // Clamping lets pulls at the top reach the sheet on both Android and iOS.
  static const scrollPhysics = ClampingScrollPhysics(
    parent: AlwaysScrollableScrollPhysics(),
  );

  final BoxDecoration decoration;
  final Widget header;
  final Widget body;
  final Widget? footer;
  final bool expandBody;

  @override
  State<SwipeDismissibleSheet> createState() => _SwipeDismissibleSheetState();
}

class _SwipeDismissibleSheetState extends State<SwipeDismissibleSheet> {
  static const _dismissDistance = 40.0;
  static const _minimumFlingDistance = 12.0;
  static const _dismissVelocity = 600.0;

  double _offset = 0;
  bool _returning = false;
  bool _pullingFromTop = false;

  void _move(double delta) {
    final offset = (_offset + delta).clamp(0.0, double.infinity);
    if (offset == _offset) return;
    setState(() {
      _offset = offset;
      _returning = false;
    });
  }

  void _reset() {
    _pullingFromTop = false;
    if (_offset == 0) return;
    setState(() {
      _returning = true;
      _offset = 0;
    });
  }

  void _finish([double velocity = 0]) {
    _pullingFromTop = false;
    final downwardFling =
        _offset >= _minimumFlingDistance && velocity >= _dismissVelocity;
    if ((_offset >= _dismissDistance || downwardFling) &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    } else {
      _reset();
    }
  }

  bool _handleScroll(ScrollNotification event) {
    if (event.depth != 0) return false;

    if (event is ScrollStartNotification) {
      _pullingFromTop =
          event.dragDetails != null &&
          event.metrics.pixels <= event.metrics.minScrollExtent;
    } else if (_pullingFromTop) {
      if (event is OverscrollNotification &&
          event.dragDetails != null &&
          event.overscroll < 0) {
        _move(-event.overscroll);
      } else if (event is ScrollUpdateNotification &&
          event.dragDetails != null &&
          event.metrics.pixels > event.metrics.minScrollExtent) {
        // This gesture is scrolling the content, even if it later reaches top.
        _reset();
      } else if (event is ScrollEndNotification) {
        _finish(event.dragDetails?.primaryVelocity ?? 0);
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _offset),
      duration: _returning ? const Duration(milliseconds: 150) : Duration.zero,
      curve: Curves.easeOut,
      builder: (context, offset, child) =>
          Transform.translate(offset: Offset(0, offset), child: child),
      child: Container(
        decoration: widget.decoration,
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: widget.expandBody
                ? MainAxisSize.max
                : MainAxisSize.min,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) => _reset(),
                onVerticalDragUpdate: (event) => _move(event.delta.dy),
                onVerticalDragEnd: (event) =>
                    _finish(event.primaryVelocity ?? 0),
                onVerticalDragCancel: _reset,
                child: widget.header,
              ),
              Flexible(
                fit: widget.expandBody ? FlexFit.tight : FlexFit.loose,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handleScroll,
                  child: widget.body,
                ),
              ),
              if (widget.footer case final footer?) footer,
            ],
          ),
        ),
      ),
    );
  }
}
