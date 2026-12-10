import 'dart:async';
import 'package:flutter/material.dart';

class RunningTextTicker extends StatefulWidget {
  final String text;
  final TextStyle style;

  const RunningTextTicker({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<RunningTextTicker> createState() => _RunningTextTickerState();
}

class _RunningTextTickerState extends State<RunningTextTicker> {
  late ScrollController _scrollController;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startAnimation());
  }

  void _startAnimation() async {
    while (!_isDisposed && mounted && _scrollController.hasClients) {
      final maxScroll = _scrollController.position.maxScrollExtent;
      if (maxScroll > 0) {
        // Smooth and readable scrolling speed (~24 ms per pixel)
        final durationMs = (maxScroll * 24).toInt().clamp(3000, 45000);
        await _scrollController.animateTo(
          maxScroll,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.linear,
        );
        if (_isDisposed || !mounted || !_scrollController.hasClients) break;
        await Future.delayed(const Duration(milliseconds: 600));
        if (_isDisposed || !mounted || !_scrollController.hasClients) break;
        _scrollController.jumpTo(0.0);
        await Future.delayed(const Duration(milliseconds: 400));
      } else {
        await Future.delayed(const Duration(milliseconds: 1000));
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.text, style: widget.style),
          const SizedBox(width: 48),
          Text(widget.text, style: widget.style),
          const SizedBox(width: 48),
          Text(widget.text, style: widget.style),
        ],
      ),
    );
  }
}
