// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../domain/models/notice.dart';
import '../../notices/view_models/notice_interaction_controller.dart';

/// 공지 상세 화면 (In-App WebView):
/// 원본 게시글 URL 렌더링, 반응형 표 깨짐 방지 스타일 주입, 첨부파일 다운로드 연결,
/// 우측 상단 '외부 브라우저로 열기' 및 '공유하기' 액션을 제공합니다.
class NoticeDetailScreen extends StatefulWidget {
  const NoticeDetailScreen({
    super.key,
    required this.notice,
    required this.interactionController,
  });

  final Notice notice;
  final NoticeInteractionController interactionController;

  @override
  State<NoticeDetailScreen> createState() => _NoticeDetailScreenState();
}

class _NoticeDetailScreenState extends State<NoticeDetailScreen> {
  late final WebViewController _webController;
  int _loadingProgress = 0;
  String? _webErrorDescription;
  late String _currentUrl;

  static final RegExp _downloadUrlPattern = RegExp(
    r'(/download\.do\b|\.(pdf|hwp|hwpx|doc|docx|xls|xlsx|ppt|pptx|zip|7z|rar|csv)(\?|$))',
    caseSensitive: false,
  );

  static const String _responsiveTableFixScript = r'''
(function() {
  if (document.getElementById('pnu-mobile-fix-style')) return;
  var style = document.createElement('style');
  style.id = 'pnu-mobile-fix-style';
  style.innerHTML = `
    html, body {
      max-width: 100vw !important;
      overflow-x: hidden !important;
      -webkit-text-size-adjust: 100% !important;
    }
    ._fnctWrap, .board-view, .viewCont, .board-view .txt {
      box-sizing: border-box !important;
      max-width: 100% !important;
    }
    .board-view {
      padding: 12px 14px 32px 14px !important;
    }
    .board-view img {
      max-width: 100% !important;
      height: auto !important;
    }
    .board-view table {
      display: block !important;
      width: 100% !important;
      max-width: 100% !important;
      overflow-x: auto !important;
      -webkit-overflow-scrolling: touch !important;
      border-collapse: collapse !important;
    }
  `;
  document.head.appendChild(style);
})();
''';

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.notice.url;
    widget.interactionController.markAsRead(widget.notice);
    _initWebView();
  }

  void _initWebView() {
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) {
              setState(() {
                _loadingProgress = progress;
              });
            }
          },
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _webErrorDescription = null;
              });
            }
          },
          onPageFinished: (url) async {
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _loadingProgress = 100;
              });
            }
            if (url.contains('pusan.ac.kr')) {
              try {
                await _webController.runJavaScript(_responsiveTableFixScript);
              } on Object catch (_) {
                // 외부 도메인이나 비표준 문서에서 스크립트 실행 실패 시 무시
              }
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _webErrorDescription = error.description;
              });
            }
          },
          onNavigationRequest: (request) async {
            final uri = Uri.tryParse(request.url);
            if (uri == null) {
              return NavigationDecision.prevent;
            }

            // 전화, 이메일 및 외부 앱 딥링크(intent://, navergame:// 등) 처리
            if (uri.scheme != 'http' && uri.scheme != 'https') {
              if (uri.scheme == 'mailto' || uri.scheme == 'tel') {
                await _launchExternally(uri);
              } else {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
              return NavigationDecision.prevent;
            }

            // 첨부파일 다운로드(/download.do, pdf, hwp 등) 링크는 시스템 브라우저/다운로더로 위임
            if (_downloadUrlPattern.hasMatch(request.url)) {
              await _launchExternally(
                uri,
                feedbackMessage: '첨부파일 다운로드를 위해 외부 브라우저로 연결합니다.',
              );
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      );

    final initialUri = Uri.tryParse(widget.notice.url);
    if (initialUri != null &&
        (initialUri.scheme == 'http' || initialUri.scheme == 'https')) {
      _webController.loadRequest(initialUri);
    } else {
      _webErrorDescription = '유효하지 않은 공지 URL입니다: ${widget.notice.url}';
    }
  }

  Future<void> _launchExternally(Uri uri, {String? feedbackMessage}) async {
    if (feedbackMessage != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(feedbackMessage)));
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('외부 브라우저를 열 수 없습니다.')));
    }
  }

  Future<void> _openInExternalBrowser() async {
    final targetUri = Uri.tryParse(_currentUrl);
    if (targetUri == null) {
      return;
    }
    await _launchExternally(targetUri);
  }

  Future<void> _shareNotice() async {
    final shareText = '${widget.notice.title}\n$_currentUrl';
    await SharePlus.instance.share(
      ShareParams(text: shareText, subject: widget.notice.title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.notice.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          ListenableBuilder(
            listenable: widget.interactionController,
            builder: (context, _) {
              final isBookmarked = widget.interactionController.isBookmarked(
                widget.notice,
              );
              return IconButton(
                tooltip: isBookmarked ? '북마크 해제' : '북마크 저장',
                onPressed: () {
                  widget.interactionController.toggleBookmark(widget.notice);
                },
                icon: Icon(
                  isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                ),
              );
            },
          ),
          IconButton(
            tooltip: '외부 브라우저로 열기',
            onPressed: _openInExternalBrowser,
            icon: const Icon(Icons.open_in_browser_rounded),
          ),
          IconButton(
            tooltip: '공유하기',
            onPressed: _shareNotice,
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_loadingProgress < 100 && _webErrorDescription == null)
            LinearProgressIndicator(
              value: _loadingProgress / 100.0,
              minHeight: 3,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          Expanded(
            child: _webErrorDescription != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.wifi_off_rounded,
                            size: 48,
                            color: colorScheme.error,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '원문 페이지를 불러오지 못했습니다',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _webErrorDescription!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            children: <Widget>[
                              OutlinedButton.icon(
                                onPressed: () => _webController.reload(),
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('다시 로드'),
                              ),
                              FilledButton.icon(
                                onPressed: _openInExternalBrowser,
                                icon: const Icon(Icons.open_in_browser_rounded),
                                label: const Text('외부 브라우저로 열기'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : WebViewWidget(controller: _webController),
          ),
        ],
      ),
    );
  }
}
