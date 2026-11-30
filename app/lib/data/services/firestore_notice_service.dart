import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/notice.dart';

/// Firestore `notices` 컬렉션에서 채널(`source`)별 공지사항을 실시간 스트리밍/갱신하는 서비스.
class FirestoreNoticeService {
  FirestoreNoticeService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static const String _collectionName = 'notices';

  /// 단일 필드 필터(`source == sourceId`)로 조회 후 최신순 정렬하여
  /// 신규 Firebase 프로젝트에서 별도 복합 인덱스 생성 전에도 즉시 동작하도록 보장합니다.
  Stream<List<Notice>> watchNoticesBySource(String sourceId) {
    return _db
        .collection(_collectionName)
        .where('source', isEqualTo: sourceId)
        .snapshots()
        .map(_mapAndSortSnapshot);
  }

  /// 당겨서 새로고침(Pull-to-Refresh) 시 서버에서 최신 스냅샷을 강제 재조회합니다.
  Future<List<Notice>> fetchNoticesFromServer(String sourceId) async {
    final snapshot = await _db
        .collection(_collectionName)
        .where('source', isEqualTo: sourceId)
        .get(const GetOptions(source: Source.server));
    return _mapAndSortSnapshot(snapshot);
  }

  List<Notice> _mapAndSortSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final items = snapshot.docs
        .map((doc) => Notice.fromFirestore(doc.id, doc.data()))
        .toList();
    items.sort(Notice.compareNewestFirst);
    return items;
  }
}
