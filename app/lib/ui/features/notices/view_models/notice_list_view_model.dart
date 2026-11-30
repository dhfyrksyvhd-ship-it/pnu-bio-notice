import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';
import 'notice_interaction_controller.dart';

/// 단일 탭(`source`)의 공지 목록 스트림, 새로고침, 검색·북마크 필터를 관리하는 ViewModel.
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

  final NoticeSource source;
  final NoticeRepository _repository;
  final NoticeInteractionController _interactionController;

  StreamSubscription<List<Notice>>? _subscription;

  List<Notice> _notices = const <Notice>[];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  bool _onlyBookmarked = false;

  bool get isFirebaseAvailable => _repository.isFirebaseAvailable;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<Notice> get allNotices => _notices;

  int get unreadCount =>
      _notices.where((n) => !_interactionController.isRead(n)).length;

  List<Notice> get filteredNotices {
    final normalizedQuery = _searchQuery.trim().toLowerCase();

    return _notices
        .where((notice) {
          if (_onlyBookmarked && !_interactionController.isBookmarked(notice)) {
            return false;
          }
          if (normalizedQuery.isNotEmpty) {
            final inTitle = notice.title.toLowerCase().contains(
              normalizedQuery,
            );
            final inAuthor = notice.author.toLowerCase().contains(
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

  void updateFilters({
    required String searchQuery,
    required bool onlyBookmarked,
  }) {
    if (_searchQuery == searchQuery && _onlyBookmarked == onlyBookmarked) {
      return;
    }
    _searchQuery = searchQuery;
    _onlyBookmarked = onlyBookmarked;
    notifyListeners();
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
      notifyListeners();
    } on Object catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  void _onInteractionChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _interactionController.removeListener(_onInteractionChanged);
    _subscription?.cancel();
    super.dispose();
  }
}
