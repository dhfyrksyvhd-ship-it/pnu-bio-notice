import 'package:flutter/foundation.dart';

import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';

/// 여러 탭과 상세 화면 간에 읽음 처리 및 북마크 상태를 실시간 공유하는 컨트롤러.
class NoticeInteractionController extends ChangeNotifier {
  NoticeInteractionController(this._repository)
    : _readKeys = _repository.getReadKeys(),
      _bookmarkedKeys = _repository.getBookmarkedKeys();

  final NoticeRepository _repository;

  Set<String> _readKeys;
  Set<String> _bookmarkedKeys;

  int get bookmarkedCount => _bookmarkedKeys.length;

  bool isRead(Notice notice) => _readKeys.contains(notice.storageKey);

  bool isBookmarked(Notice notice) =>
      _bookmarkedKeys.contains(notice.storageKey);

  Future<void> markAsRead(Notice notice) async {
    if (_readKeys.contains(notice.storageKey)) {
      return;
    }
    _readKeys = await _repository.markAsRead(notice);
    notifyListeners();
  }

  Future<bool> toggleBookmark(Notice notice) async {
    _bookmarkedKeys = await _repository.toggleBookmark(notice);
    final isNowBookmarked = _bookmarkedKeys.contains(notice.storageKey);
    notifyListeners();
    return isNowBookmarked;
  }
}
