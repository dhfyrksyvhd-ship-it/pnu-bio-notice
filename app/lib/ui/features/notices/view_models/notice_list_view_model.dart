import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';
import 'notice_interaction_controller.dart';

/// 단일 탭(`source`)의 공지 목록 스트림, 15개 단위 페이지네이션, 검색·북마크 필터 및
/// 일괄 읽음 처리를 관리하는 ViewModel.
class NoticeListViewModel extends ChangeNotifier {
  NoticeListViewModel({
    required this.source,
    required NoticeRepository repository,
    required NoticeInteractionController interactionController,
  }) : _repository = repository,
       _interactionController = interactionController {
    _interactionController.addListener(_onInteractionChanged);
    _subscribeStream();
  }

  /// 한 페이지당 최대 표시 게시글 수.
  static const int pageSize = 15;

  final NoticeSource source;
  final NoticeRepository _repository;
  final NoticeInteractionController _interactionController;

  StreamSubscription<List<Notice>>? _subscription;

  List<Notice> _notices = const <Notice>[];
  List<Notice> _filteredNotices = const <Notice>[];
  List<Notice> _currentPageNotices = const <Notice>[];

  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  bool _onlyBookmarked = false;
  int _currentPage = 1;

  bool get isFirebaseAvailable => _repository.isFirebaseAvailable;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<Notice> get allNotices => _notices;
  List<Notice> get filteredNotices => _filteredNotices;

  /// 현재 페이지에 렌더링할 최대 15개의 게시글 슬라이스 (`build()` 시 재연산 없음).
  List<Notice> get currentPageNotices => _currentPageNotices;

  int get currentPage => _currentPage;

  int get totalPages => _filteredNotices.isEmpty
      ? 1
      : ((_filteredNotices.length - 1) ~/ pageSize) + 1;

  bool get hasPreviousPage => _currentPage > 1;
  bool get hasNextPage => _currentPage < totalPages;

  int get unreadCount {
    var count = 0;
    for (final notice in _notices) {
      if (!_interactionController.isRead(notice)) {
        count++;
      }
    }
    return count;
  }

  void updateFilters({
    required String searchQuery,
    required bool onlyBookmarked,
  }) {
    if (_searchQuery == searchQuery && _onlyBookmarked == onlyBookmarked) {
      return;
    }
    _searchQuery = searchQuery;
    _onlyBookmarked = onlyBookmarked;
    _currentPage = 1;
    _recomputePaginationCache();
    notifyListeners();
  }

  /// 지정한 페이지 번호(1-based)로 이동합니다. 페이지가 실제로 변경되면 `true`를 반환합니다.
  bool setPage(int page) {
    final clamped = page.clamp(1, totalPages);
    if (clamped == _currentPage) {
      return false;
    }
    _currentPage = clamped;
    _recomputePageSliceOnly();
    notifyListeners();
    return true;
  }

  /// 현재 탭에 속한 모든 게시글을 일괄 읽음 처리하고 새로 읽음 처리된 개수를 반환합니다.
  Future<int> markAllTabNoticesAsRead() {
    return _interactionController.markAllAsRead(_notices);
  }

  void _recomputePaginationCache() {
    final normalizedQuery = _searchQuery.trim().toLowerCase();

    if (!_onlyBookmarked && normalizedQuery.isEmpty) {
      _filteredNotices = _notices;
    } else {
      _filteredNotices = _notices
          .where((notice) {
            if (_onlyBookmarked &&
                !_interactionController.isBookmarked(notice)) {
              return false;
            }
            if (normalizedQuery.isNotEmpty) {
              final inTitle = notice.searchableTitleLower.contains(
                normalizedQuery,
              );
              final inAuthor = notice.searchableAuthorLower.contains(
                normalizedQuery,
              );
              if (!inTitle && !inAuthor) {
                return false;
              }
            }
            return true;
          })
          .toList(growable: false);
    }

    _currentPage = _currentPage.clamp(1, totalPages);
    _recomputePageSliceOnly();
  }

  void _recomputePageSliceOnly() {
    if (_filteredNotices.isEmpty) {
      _currentPageNotices = const <Notice>[];
      return;
    }
    final start = (_currentPage - 1) * pageSize;
    final end = (start + pageSize).clamp(0, _filteredNotices.length);
    _currentPageNotices = _filteredNotices.sublist(start, end);
  }

  void _subscribeStream() {
    if (!_repository.isFirebaseAvailable) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    _subscription?.cancel();
    _subscription = _repository
        .watchNotices(source.id)
        .listen(
          (items) {
            _notices = items;
            _isLoading = false;
            _errorMessage = null;
            _recomputePaginationCache();
            notifyListeners();
          },
          onError: (Object error) {
            _isLoading = false;
            _errorMessage = error.toString();
            notifyListeners();
          },
        );
  }

  Future<void> refresh() async {
    if (!_repository.isFirebaseAvailable) {
      return;
    }
    try {
      final freshItems = await _repository.refreshNotices(source.id);
      _notices = freshItems;
      _errorMessage = null;
      _recomputePaginationCache();
      notifyListeners();
    } on Object catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  void _onInteractionChanged() {
    // 북마크 전용 필터가 켜져 있을 때만 필터 목록을 재계산하고,
    // 일반 읽음 변경 시에는 리스트 재할당 없이 가볍게 리빌드만 수행합니다.
    if (_onlyBookmarked) {
      _recomputePaginationCache();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _interactionController.removeListener(_onInteractionChanged);
    _subscription?.cancel();
    super.dispose();
  }
}
