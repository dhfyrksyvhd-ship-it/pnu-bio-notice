import '../../domain/models/notice.dart';
import '../services/firestore_notice_service.dart';
import '../services/local_preferences_service.dart';

/// 공지 목록 조회(Firestore)와 읽음·북마크 상태(SharedPreferences)를 통합 관리하는 리포지토리.
class NoticeRepository {
  NoticeRepository({
    required this.isFirebaseAvailable,
    required FirestoreNoticeService firestoreService,
    required LocalPreferencesService preferencesService,
  }) : _firestoreService = firestoreService,
       _preferencesService = preferencesService;

  final bool isFirebaseAvailable;
  final FirestoreNoticeService _firestoreService;
  final LocalPreferencesService _preferencesService;

  Stream<List<Notice>> watchNotices(String sourceId) {
    if (!isFirebaseAvailable) {
      return Stream<List<Notice>>.value(const <Notice>[]);
    }
    return _firestoreService.watchNoticesBySource(sourceId);
  }

  Future<List<Notice>> refreshNotices(String sourceId) async {
    if (!isFirebaseAvailable) {
      return const <Notice>[];
    }
    return _firestoreService.fetchNoticesFromServer(sourceId);
  }

  Set<String> getReadKeys() => _preferencesService.getReadNoticeKeys();

  Future<Set<String>> markAsRead(Notice notice) {
    return _preferencesService.markNoticeAsRead(notice.storageKey);
  }

  Future<Set<String>> markAllAsRead(Iterable<String> storageKeys) {
    return _preferencesService.markNoticesAsReadBatch(storageKeys);
  }

  Set<String> getBookmarkedKeys() => _preferencesService.getBookmarkedKeys();

  Future<Set<String>> toggleBookmark(Notice notice) {
    return _preferencesService.toggleBookmark(notice.storageKey);
  }
}
