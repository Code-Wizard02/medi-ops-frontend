import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

class ScrollableConsentBody extends StatefulWidget {
  const ScrollableConsentBody({
    super.key,
    required this.markdownContent,
    required this.onScrolledToEnd,
  });

  final String markdownContent;
  final ValueChanged<bool> onScrolledToEnd;

  @override
  State<ScrollableConsentBody> createState() => _ScrollableConsentBodyState();
}

class _ScrollableConsentBodyState extends State<ScrollableConsentBody> {
  final ScrollController _scrollController = ScrollController();
  bool _hasScrolledToEnd = false;
  static const double _threshold = 50.0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scrollListener);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients &&
          _scrollController.position.maxScrollExtent <= 0) {
        _notifyScrolledToEnd();
      }
    });
  }

  void _scrollListener() {
    if (_hasScrolledToEnd) return;

    if (_scrollController.hasClients &&
        _scrollController.offset >=
            (_scrollController.position.maxScrollExtent - _threshold)) {
      _notifyScrolledToEnd();
    }
  }

  void _notifyScrolledToEnd() {
    setState(() {
      _hasScrolledToEnd = true;
    });
    widget.onScrolledToEnd(true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_scrollListener);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: Markdown(
        controller: _scrollController,
        data: widget.markdownContent,
        selectable: true,
        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
          p: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
        ),
      ),
    );
  }
}