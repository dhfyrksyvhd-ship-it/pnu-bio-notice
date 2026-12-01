import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/notice.dart';

/// Firestore `notices` 컬렉션에서 채널(`source`)별 공지사항을 실시간 스트리밍/갱신하는 서비스.
class FirestoreNoticeService {
  FirestoreNoticeService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static const String _collectionName = 'notices';

  /// 탭당 최대 조회 문서 수 상한 (15개 × 15페이지 = 최신 225개).
  static const int maxNoticesPerSource = 225;

  /// 서버 측 `id_num` 내림차순 + `limit(225)` 쿼리를 우선 시도하고,
  /// 아직 Firebase 콘솔에 복합 인덱스가 생성되지 않은 경우(`failed-precondition`)에는
  /// 단일 필드 쿼리 + 클라이언트 최신순 상위 225개 슬라이싱으로 자동 폴백합니다.
  Stream<List<Notice>> watchNoticesBySource(String sourceId) {
    final controller = StreamController<List<Notice>>();
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? activeSub;

    void listenFallback() {
      activeSub?.cancel();
      activeSub = _db
          .collection(_collectionName)
          .where('source', isEqualTo: sourceId)
          .snapshots()
          .listen(
            (snapshot) {
              if (!controller.isClosed) {
                controller.add(_mapSortAndCapSnapshot(snapshot));
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!controller.isClosed) {
                controller.addError(error, stackTrace);
              }
            },
          );
    }

    activeSub = _db
        .collection(_collectionName)
        .where('source', isEqualTo: sourceId)
        .orderBy('id_num', descending: true)
        .limit(maxNoticesPerSource)
        .snapshots()
        .listen(
          (snapshot) {
            if (!controller.isClosed) {
              controller.add(_mapSortAndCapSnapshot(snapshot));
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (error is FirebaseException &&
                error.code == 'failed-precondition') {
              listenFallback();
              return;
            }
            if (!controller.isClosed) {
              controller.addError(error, stackTrace);
            }
          },
        );

    controller.onCancel = () async {
      await activeSub?.cancel();
    };

    return controller.stream;
  }

  /// 당겨서 새로고침(Pull-to-Refresh) 시 서버에서 최신 스냅샷(최대 225건)을 강제 재조회합니다.
  Future<List<Notice>> fetchNoticesFromServer(String sourceId) async {
    try {
      final indexedSnapshot = await _db
          .collection(_collectionName)
          .where('source', isEqualTo: sourceId)
          .orderBy('id_num', descending: true)
          .limit(maxNoticesPerSource)
          .get(const GetOptions(source: Source.server));
      return _mapSortAndCapSnapshot(indexedSnapshot);
    } on FirebaseException catch (error) {
      if (error.code != 'failed-precondition') {
        rethrow;
      }
      final fallbackSnapshot = await _db
          .collection(_collectionName)
          .where('source', isEqualTo: sourceId)
          .get(const GetOptions(source: Source.server));
      return _mapSortAndCapSnapshot(fallbackSnapshot);
    }
  }

  List<Notice> _mapSortAndCapSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final items = snapshot.docs
        .map((doc) => Notice.fromFirestore(doc.id, doc.data()))
        .toList();
    items.sort(Notice.compareNewestFirst);
    if (items.length > maxNoticesPerSource) {
      return items.sublist(0, maxNoticesPerSource);
    }
    return items;
  }
}
