// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';
import '../view_models/notice_interaction_controller.dart';
import '../view_models/notice_list_view_model.dart';
import 'widgets/notice_card.dart';

/// 단일 탭(`NoticeSource`)의 공지 리스트 뷰 (15개 페이지네이션 + `AutomaticKeepAliveClientMixin`).
class NoticeTabView extends StatefulWidget {
  const NoticeTabView({
    super.key,
    required this.source,
    required this.repository,
    required this.interactionController,
    required this.searchQuery,
    required this.onlyBookmarked,
    required this.onOpenNotice,
    required this.onOpenLiveBoard,
  });

  final NoticeSource source;
  final NoticeRepository repository;
  final NoticeInteractionController interactionController;
  final String searchQuery;
  final bool onlyBookmarked;
  final ValueChanged<Notice> onOpenNotice;
  final ValueChanged<NoticeSource> onOpenLiveBoard;

  @override
  State<NoticeTabView> createState() => NoticeTabViewState();
}

class NoticeTabViewState extends State<NoticeTabView>
    with AutomaticKeepAliveClientMixin {
  late final NoticeListViewModel _viewModel;
  final ScrollController _scrollController = ScrollController();

  @override
  bool get wantKeepAlive => true;

  /// 현재 탭의 모든 게시글을 일괄 읽음 처리하고 변경된 글 개수를 반환합니다.
  Future<int> markAllTabNoticesAsRead() {
    return _viewModel.markAllTabNoticesAsRead();
  }

  @override
  void initState() {
    super.initState();
    _viewModel =
        NoticeListViewModel(
          source: widget.source,
          repository: widget.repository,
          interactionController: widget.interactionController,
        )..updateFilters(
          searchQuery: widget.searchQuery,
          onlyBookmarked: widget.onlyBookmarked,
        );
  }

  @override
  void didUpdateWidget(covariant NoticeTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery ||
        oldWidget.onlyBookmarked != widget.onlyBookmarked) {
      _viewModel.updateFilters(
        searchQuery: widget.searchQuery,
        onlyBookmarked: widget.onlyBookmarked,
      );
      _scrollToTop();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _handlePageSelected(int targetPage) {
    if (_viewModel.setPage(targetPage)) {
      _scrollToTop();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        if (!_viewModel.isFirebaseAvailable) {
          return _FirebaseSetupNoticeCard(
            source: widget.source,
            onOpenLiveBoard: () => widget.onOpenLiveBoard(widget.source),
          );
        }

        if (_viewModel.isLoading && _viewModel.allNotices.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (_viewModel.errorMessage != null && _viewModel.allNotices.isEmpty) {
          return _StateFeedbackView(
            icon: Icons.cloud_off_rounded,
            title: '공지사항을 불러오지 못했습니다',
            subtitle: _viewModel.errorMessage!,
            actionLabel: '다시 시도',
            onAction: _viewModel.refresh,
          );
        }

        final pageNotices = _viewModel.currentPageNotices;
        final now = DateTime.now();

        return RefreshIndicator(
          onRefresh: _viewModel.refresh,
          child: pageNotices.isEmpty
              ? ListView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 72,
                  ),
                  children: <Widget>[
                    _EmptyListContent(
                      onlyBookmarked: widget.onlyBookmarked,
                      searchQuery: widget.searchQuery,
                      sourceName: widget.source.name,
                    ),
                  ],
                )
              : ListView.builder(
                  key: PageStorageKey<String>('scroll_${widget.source.id}'),
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  // 최대 15개 게시글 + 맨 아래 페이지네이션 바 1개
                  itemCount: pageNotices.length + 1,
                  itemBuilder: (context, index) {
                    if (index == pageNotices.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _PaginationBar(
                          currentPage: _viewModel.currentPage,
                          totalPages: _viewModel.totalPages,
                          onPageSelected: _handlePageSelected,
                        ),
                      );
                    }

                    final notice = pageNotices[index];
                    final isRead = widget.interactionController.isRead(notice);
                    final isBookmarked = widget.interactionController
                        .isBookmarked(notice);
                    final isNew = notice.isRecent(now: now);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: NoticeCard(
                        key: ValueKey<String>(notice.storageKey),
                        notice: notice,
                        isRead: isRead,
                        isBookmarked: isBookmarked,
                        isNew: isNew,
                        onTap: () => widget.onOpenNotice(notice),
                        onToggleBookmark: () async {
                          final added = await widget.interactionController
                              .toggleBookmark(notice);
                          if (!context.mounted) {
                            return;
                          }
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                duration: const Duration(seconds: 1),
                                content: Text(
                                  added ? '북마크에 추가했습니다.' : '북마크를 해제했습니다.',
                                ),
                              ),
                            );
                        },
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

/// 목록 하단 페이지 이동 바: `<` (이전), 최대 5개 페이지 번호 버튼, `>` (다음).
class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.currentPage,
    required this.totalPages,
    required this.onPageSelected,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageSelected;

  static const int _maxVisiblePages = 5;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    var startPage = (currentPage - 2).clamp(1, totalPages);
    final endPage = (startPage + _maxVisiblePages - 1).clamp(1, totalPages);
    if (endPage - startPage + 1 < _maxVisiblePages) {
      startPage = (endPage - _maxVisiblePages + 1).clamp(1, totalPages);
    }

    final canGoPrevious = currentPage > 1;
    final canGoNext = currentPage < totalPages;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          IconButton(
            tooltip: '이전 페이지',
            visualDensity: VisualDensity.compact,
            onPressed: canGoPrevious
                ? () => onPageSelected(currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          const SizedBox(width: 4),
          for (int page = startPage; page <= endPage; page++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _PageNumberButton(
                page: page,
                isSelected: page == currentPage,
                colorScheme: colorScheme,
                onTap: () => onPageSelected(page),
              ),
            ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '다음 페이지',
            visualDensity: VisualDensity.compact,
            onPressed: canGoNext ? () => onPageSelected(currentPage + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _PageNumberButton extends StatelessWidget {
  const _PageNumberButton({
    required this.page,
    required this.isSelected,
    required this.colorScheme,
    required this.onTap,
  });

  final int page;
  final bool isSelected;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? colorScheme.primary : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        onTap: isSelected ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: isSelected
              ? null
              : BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
          child: Text(
            '$page',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyListContent extends StatelessWidget {
  const _EmptyListContent({
    required this.onlyBookmarked,
    required this.searchQuery,
    required this.sourceName,
  });

  final bool onlyBookmarked;
  final String searchQuery;
  final String sourceName;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final IconData icon;
    final String title;
    final String subtitle;

    if (onlyBookmarked) {
      icon = Icons.bookmarks_outlined;
      title = '저장한 북마크 공지가 없습니다';
      subtitle = '중요한 공지 우측의 북마크 아이콘을 눌러 모아보세요.';
    } else if (searchQuery.trim().isNotEmpty) {
      icon = Icons.search_off_rounded;
      title = '"${searchQuery.trim()}" 검색 결과가 없습니다';
      subtitle = '다른 키워드(예: 장학, 업데이트, 리센느)로 검색해보세요.';
    } else {
      icon = Icons.notifications_none_rounded;
      title = '$sourceName 게시글이 비어 있습니다';
      subtitle = '크롤러 최초 실행 후 목록이 실시간으로 표시됩니다.\n화면을 아래로 당겨 새로고침할 수 있습니다.';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 52, color: colorScheme.outline),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _StateFeedbackView extends StatelessWidget {
  const _StateFeedbackView({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 48, color: colorScheme.error),
            const SizedBox(height: 14),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _FirebaseSetupNoticeCard extends StatelessWidget {
  const _FirebaseSetupNoticeCard({
    required this.source,
    required this.onOpenLiveBoard,
  });

  final NoticeSource source;
  final VoidCallback onOpenLiveBoard;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CircleAvatar(
                  radius: 28,
                  backgroundColor: colorScheme.primaryContainer,
                  child: Icon(
                    Icons.cloud_sync_outlined,
                    size: 28,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Firebase 연동 설정 대기 중',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '실시간 공지 스트림 및 FCM 푸시 알림을 활성화하려면 루트의 SETUP_GUIDE.md 안내에 따라 '
                  'google-services.json(Android) 또는 GoogleService-Info.plist(iOS)를 배치해 주세요.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onOpenLiveBoard,
                  icon: const Icon(Icons.language_rounded),
                  label: Text('${source.name} 실시간 웹 게시판 바로 열기'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
