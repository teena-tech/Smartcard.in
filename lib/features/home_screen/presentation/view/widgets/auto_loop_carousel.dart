import 'dart:async';
import 'package:flutter/material.dart';

class AutoLoopCarousel extends StatefulWidget {
  final int itemCount;
  final int initialIndex;
  final Widget Function(BuildContext context, int realIndex, int virtualIndex) itemBuilder;
  final Function(int realIndex)? onPageChanged;
  final double viewportFraction;
  final Duration animationDuration;
  final Curve animationCurve;
  final Duration autoScrollInterval;

  final bool autoScroll;

  const AutoLoopCarousel({
    super.key,
    required this.itemCount,
    this.initialIndex = 0,
    required this.itemBuilder,
    this.onPageChanged,
    this.viewportFraction = 1.0,
    this.animationDuration = const Duration(milliseconds: 500),
    this.animationCurve = Curves.easeInOut,
    this.autoScrollInterval = const Duration(seconds: 3),
    this.autoScroll = true,
  });

  @override
  State<AutoLoopCarousel> createState() => _AutoLoopCarouselState();
}

class _AutoLoopCarouselState extends State<AutoLoopCarousel>
    with WidgetsBindingObserver {
  PageController? _pageController;
  late int _virtualPage;
  static const int _multiplier = 10000;

  Timer? _autoPlayTimer;
  Timer? _inactivityTimer;
  bool _isUserDragging = false;

  int _virtualPageFor(int itemCount, int initialIndex) {
    if (itemCount <= 1) return 0;
    final clamped = initialIndex.clamp(0, itemCount - 1);
    return (_multiplier ~/ 2) * itemCount + clamped;
  }

  void _initController({bool deferDispose = false}) {
    final oldController = _pageController;
    _virtualPage = _virtualPageFor(widget.itemCount, widget.initialIndex);
    _pageController = PageController(
      initialPage: _virtualPage,
      viewportFraction: widget.viewportFraction,
    );
    if (oldController != null) {
      if (deferDispose) {
        WidgetsBinding.instance.addPostFrameCallback((_) => oldController.dispose());
      } else {
        oldController.dispose();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initController();
    if (widget.autoScroll) {
      _startAutoPlay();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.autoScroll) _startAutoPlay();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _stopAutoPlay();
      _inactivityTimer?.cancel();
    }
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
    if (!widget.autoScroll || widget.itemCount <= 1) return;
    _autoPlayTimer = Timer.periodic(widget.autoScrollInterval, (_) {
      final controller = _pageController;
      if (!mounted || !widget.autoScroll || widget.itemCount <= 1 || controller == null) {
        return;
      }
      if (controller.hasClients && controller.position.hasPixels) {
        final current = controller.page?.round() ?? _virtualPage;
        controller.animateToPage(
          current + 1,
          duration: widget.animationDuration,
          curve: widget.animationCurve,
        );
      }
    });
  }

  void _stopAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  void _scheduleResumeAutoPlay() {
    if (!widget.autoScroll || widget.itemCount <= 1) return;
    _stopAutoPlay();
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer(widget.autoScrollInterval, () {
      if (mounted && widget.autoScroll) {
        _startAutoPlay();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AutoLoopCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.itemCount != widget.itemCount) {
      _initController(deferDispose: true);
    } else if (widget.itemCount > 1 && oldWidget.initialIndex != widget.initialIndex) {
      final currentRealIndex = _virtualPage % widget.itemCount;
      final targetRealIndex = widget.initialIndex.clamp(0, widget.itemCount - 1);
      if (currentRealIndex != targetRealIndex) {
        var delta = targetRealIndex - currentRealIndex;
        if (delta.abs() > widget.itemCount / 2) {
          delta = delta > 0 ? delta - widget.itemCount : delta + widget.itemCount;
        }
        final targetVirtual = (_virtualPage + delta).clamp(0, _multiplier * widget.itemCount - 1);
        _virtualPage = targetVirtual;
        final controller = _pageController;
        if (controller != null && controller.hasClients) {
          controller.animateToPage(
            targetVirtual,
            duration: widget.animationDuration,
            curve: widget.animationCurve,
          );
          if (widget.autoScroll) {
            _scheduleResumeAutoPlay();
          }
        }
      }
    }

    if (!widget.autoScroll || widget.itemCount <= 1) {
      _isUserDragging = false;
      _stopAutoPlay();
      _inactivityTimer?.cancel();
      _inactivityTimer = null;
    } else if (!oldWidget.autoScroll ||
        oldWidget.itemCount != widget.itemCount ||
        (!_isUserDragging &&
            (_autoPlayTimer == null || !_autoPlayTimer!.isActive) &&
            (_inactivityTimer == null || !_inactivityTimer!.isActive))) {
      _isUserDragging = false;
      _startAutoPlay();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoPlayTimer?.cancel();
    _inactivityTimer?.cancel();
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount <= 0) return const SizedBox.shrink();

    final controller = _pageController!;

    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        if (notification is ScrollStartNotification && notification.dragDetails != null) {
          _isUserDragging = true;
          _stopAutoPlay();
          _inactivityTimer?.cancel();
        } else if (notification is ScrollEndNotification && _isUserDragging) {
          _isUserDragging = false;
          _scheduleResumeAutoPlay();
        }
        return false;
      },
      child: PageView.builder(
        key: ValueKey('auto_loop_pv_${widget.itemCount}'),
        controller: controller,
        physics: const PageScrollPhysics(),
        itemCount: widget.itemCount <= 1 ? widget.itemCount : null,
        onPageChanged: (virtualPage) {
          _virtualPage = virtualPage;
          final realIndex = widget.itemCount <= 1 ? 0 : virtualPage % widget.itemCount;
          if (widget.onPageChanged != null) widget.onPageChanged!(realIndex);
        },
        itemBuilder: (context, virtualIndex) {
          final realIndex = widget.itemCount <= 1 ? 0 : virtualIndex % widget.itemCount;
          return widget.itemBuilder(context, realIndex, virtualIndex);
        },
      ),
    );
  }
}
