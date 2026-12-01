import 'package:flutter/foundation.dart';

import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';

/// 여러 탭과 상세 화면 간에 읽음 처리 및 북마크 상태를 메모리 `Set`으로 `O(1)` 공유하는 컨트롤러.
class NoticeInteractionController extends ChangeNotifier {
  NoticeInteractionController(this._repository)
    : _readKeys = _repository.getReadKeys(),
      _bookmarkedKeys = _repository.getBookmarkedKeys();

  final NoticeRepository _repository;

  /// 디스크 조회 없이 `build()`에서 즉시 `O(1)` 조회가 가능한 인메모리 캐시.
  Set<String> _readKeys;
  Set<String> _bookmarkedKeys;

  int get bookmarkedCount => _bookmarkedKeys.length;

  bool isRead(Notice notice) => _readKeys.contains(notice.storageKey);

  bool isBookmarked(Notice notice) =>
      _bookmarkedKeys.contains(notice.storageKey);

  Future<void> markAsRead(Notice notice) async {
    final key = notice.storageKey;
    if (_readKeys.contains(key)) {
      return;
    }
    _readKeys = <String>{..._readKeys, key};
    notifyListeners();
    await _repository.markAsRead(notice);
  }

  /// 전달받은 게시글 목록 중 안 읽은 항목들을 한 번에 읽음 처리하고 일괄(batch) 저장합니다.
  ///
  /// 새로 읽음 처리된 게시글 수를 반환합니다 (`0`이면 이미 모두 읽은 상태).
  Future<int> markAllAsRead(Iterable<Notice> notices) async {
    final unreadKeys = <String>[];
    for (final notice in notices) {
      final key = notice.storageKey;
      if (!_readKeys.contains(key)) {
        unreadKeys.add(key);
      }
    }
    if (unreadKeys.isEmpty) {
      return 0;
    }

    // 메모리 캐시를 먼저 갱신해 UI에 지연 없이 즉시 반영한 뒤 단일 디스크 쓰기 수행
    _readKeys = <String>{..._readKeys, ...unreadKeys};
    notifyListeners();
    await _repository.markAllAsRead(unreadKeys);
    return unreadKeys.length;
  }

  Future<bool> toggleBookmark(Notice notice) async {
    _bookmarkedKeys = await _repository.toggleBookmark(notice);
    final isNowBookmarked = _bookmarkedKeys.contains(notice.storageKey);
    notifyListeners();
    return isNowBookmarked;
  }
}
