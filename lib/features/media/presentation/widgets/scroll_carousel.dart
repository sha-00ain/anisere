import 'package:flutter/material.dart';

/// A horizontal list with left and right buttons, for use with a mouse.
///
/// The buttons show on desktop (Windows, macOS, Linux) and only when there is more to scroll in
/// that direction. Each click moves by about one screen. Dragging with the mouse and Shift plus
/// the mouse wheel also scroll the list. On phones the buttons are hidden (touch scrolling),
/// unless [showArrows] is set.
class ScrollCarousel extends StatefulWidget {
  const ScrollCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.separatorWidth = 12,
    this.arrowTop = 70,
    this.showArrows,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double separatorWidth;

  /// Distance of the buttons from the top (put them at the middle of the posters).
  final double arrowTop;

  /// Null shows the buttons on desktop only.
  final bool? showArrows;

  @override
  State<ScrollCarousel> createState() => _ScrollCarouselState();
}

class _ScrollCarouselState extends State<ScrollCarousel> {
  final ScrollController _controller = ScrollController();
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_update);
    _scheduleUpdate();
  }

  @override
  void didUpdateWidget(ScrollCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount) {
      _scheduleUpdate();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scheduleUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((Duration timeStamp) => _update());
  }

  void _update() {
    if (!mounted || !_controller.hasClients || !_controller.position.hasContentDimensions) {
      return;
    }
    final ScrollPosition position = _controller.position;
    final bool left = position.pixels > position.minScrollExtent + 1;
    final bool right = position.pixels < position.maxScrollExtent - 1;
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _scrollBy(int direction) {
    if (!_controller.hasClients) {
      return;
    }
    final ScrollPosition position = _controller.position;
    final double target = (position.pixels + direction * position.viewportDimension * 0.85)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  bool _isDesktop(TargetPlatform platform) {
    return platform == TargetPlatform.windows ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux;
  }

  @override
  Widget build(BuildContext context) {
    final bool arrows = widget.showArrows ?? _isDesktop(Theme.of(context).platform);
    final Widget list = NotificationListener<ScrollMetricsNotification>(
      onNotification: (ScrollMetricsNotification notification) {
        _scheduleUpdate();
        return false;
      },
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        // Cards that scroll far out of view are released.
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: widget.itemCount,
        separatorBuilder: (BuildContext context, int index) =>
            SizedBox(width: widget.separatorWidth),
        itemBuilder: widget.itemBuilder,
      ),
    );
    if (!arrows) {
      return list;
    }
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        list,
        if (_canScrollLeft)
          Positioned(
            left: 4,
            top: widget.arrowTop,
            child: _ArrowButton(
              icon: Icons.chevron_left,
              tooltip: 'Scroll left',
              onPressed: () => _scrollBy(-1),
            ),
          ),
        if (_canScrollRight)
          Positioned(
            right: 4,
            top: widget.arrowTop,
            child: _ArrowButton(
              icon: Icons.chevron_right,
              tooltip: 'Scroll right',
              onPressed: () => _scrollBy(1),
            ),
          ),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.7),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, size: 28),
        color: Colors.white,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
