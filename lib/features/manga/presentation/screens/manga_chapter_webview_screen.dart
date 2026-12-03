import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../app/app_colors.dart';

class MangaChapterWebViewScreen extends StatefulWidget {
  const MangaChapterWebViewScreen({
    super.key,
    required this.title,
    required this.url,
    required this.sourceId,
  });

  final String title;
  final String url;
  final String sourceId;

  @override
  State<MangaChapterWebViewScreen> createState() =>
      _MangaChapterWebViewScreenState();
}

class _MangaChapterWebViewScreenState
    extends State<MangaChapterWebViewScreen> {
  WebViewController? _controller;

  int _progress = 0;
  String? _error;
  bool _allowPop = false;
  bool _handlingBack = false;

  String? get _allowedDomain {
    switch (widget.sourceId) {
      case 'mangafire':
        return 'mangafire.to';
      case 'comix':
        return 'comix.to';
      default:
        return null;
    }
  }

  bool _isAllowedUrl(Uri uri) {
    final domain = _allowedDomain;

    if (domain == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.port != 443 && uri.hasPort)) {
      return false;
    }

    return uri.host == domain || uri.host.endsWith('.$domain');
  }

  @override
  void initState() {
    super.initState();

    final uri = Uri.tryParse(widget.url);

    if (uri == null || !_isAllowedUrl(uri)) {
      _error = 'This chapter URL is not valid for this source.';
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) {
              setState(() => _progress = progress);
            }
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              setState(() {
                _error = 'Could not load this chapter page.';
              });
            }
          },
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);

            if (target == null ||
                target.scheme != 'https' ||
                !target.hasAuthority ||
                target.host.isEmpty) {
              return NavigationDecision.prevent;
            }

            // Keep frame and top-level navigations on this source.
            // Normal image, script, and stylesheet requests are unaffected.
            return _isAllowedUrl(target)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(uri);
  }

  Future<void> _handleBack() async {
    if (_handlingBack || _allowPop) return;

    _handlingBack = true;

    try {
      final controller = _controller;

      if (controller != null &&
          _error == null &&
          await controller.canGoBack()) {
        await controller.goBack();
        return;
      }

      if (!mounted) return;

      setState(() => _allowPop = true);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pop();
        }
      });
    } finally {
      _handlingBack = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _handleBack,
          ),
        ),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              )
            : _controller == null
                ? const Center(
                    child: Text('Chapter viewer unavailable'),
                  )
                : Column(
                    children: [
                      if (_progress < 100)
                        LinearProgressIndicator(
                          value: _progress == 0 ? null : _progress / 100,
                        ),
                      Expanded(
                        child: WebViewWidget(
                          controller: _controller!,
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
