// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pnu_bio_notice/app.dart';
import 'package:pnu_bio_notice/core/constants/notice_sources.dart';
import 'package:pnu_bio_notice/core/theme/pnu_theme.dart';
import 'package:pnu_bio_notice/data/repositories/notice_repository.dart';
import 'package:pnu_bio_notice/data/repositories/notification_settings_repository.dart';
import 'package:pnu_bio_notice/data/services/firestore_notice_service.dart';
import 'package:pnu_bio_notice/data/services/local_preferences_service.dart';
import 'package:pnu_bio_notice/data/services/push_notification_service.dart';
import 'package:pnu_bio_notice/domain/models/notice.dart';
import 'package:pnu_bio_notice/ui/features/notices/view_models/notice_interaction_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNoticeRepository extends NoticeRepository {
  _FakeNoticeRepository({
    required super.preferencesService,
    required List<Notice> seedNotices,
  }) : _seedNotices = seedNotices,
       super(
         isFirebaseAvailable: true,
         firestoreService: FirestoreNoticeService(),
       );

  final List<Notice> _seedNotices;

  @override
  Stream<List<Notice>> watchNotices(String sourceId) {
    final filtered = _seedNotices
        .where((n) => n.source == sourceId)
        .toList(growable: false);
    return Stream<List<Notice>>.value(filtered);
  }

  @override
  Future<List<Notice>> refreshNotices(String sourceId) async {
    return _seedNotices
        .where((n) => n.source == sourceId)
        .toList(growable: false);
  }
}

void main() {
  group('Notice domain model & PNU config tests', () {
    test('extracts categoryTag, displayTitle, and sorts newest first', () {
      final older = Notice.fromFirestore('1474028', <String, dynamic>{
        'id': '1474028',
        'id_num': 1474028,
        'source': 'biology',
        'title': '[신청안내] 2027학년도 1학기 국가장학금 1차 신청 안내',
        'author': '생명과학과',
        'date': '2026.11.18',
        'url':
            'https://biology.pusan.ac.kr/bbs/biology/434/1474028/artclView.do',
      });
      final newer = Notice.fromFirestore('1475220', <String, dynamic>{
        'id': '1475220',
        'id_num': 1475220,
        'source': 'biology',
        'title': '[장학] 2027학년도 1학기 국가근로장학금 신청 안내',
        'author': '생명과학과',
        'date': '2026.11.26',
        'url':
            'https://biology.pusan.ac.kr/bbs/biology/434/1475220/artclView.do',
      });

      expect(older.categoryTag, '신청안내');
      expect(older.displayTitle, '2027학년도 1학기 국가장학금 1차 신청 안내');
      expect(newer.isRecent(now: DateTime(2026, 11, 28)), isTrue);

      final list = <Notice>[older, newer]..sort(Notice.compareNewestFirst);
      expect(list.first.id, '1475220');
    });

    test('PNU theme primary color and biology source registry match spec', () {
      expect(PnuTheme.pnuNavy, const Color(0xFF003876));
      expect(kNoticeSources.first.id, 'biology');
      expect(kNoticeSources.first.name, '생명과학과');
      expect(kNoticeSources.first.allTopic, 'pnu_bio_all');
      expect(kNoticeSources.first.keywordTopics.length, 4);
    });
  });

  group('PnuNoticeApp widget integration tests', () {
    testWidgets(
      'renders scrollable biology tab, search, bookmark filter, and settings toggles',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final prefsService = LocalPreferencesService(prefs);

        final sampleNotices = <Notice>[
          const Notice(
            id: '1475220',
            idNum: 1475220,
            source: 'biology',
            title: '[신청안내] 국가장학금 1차 신청 안내',
            author: '생명과학과',
            date: '2026.11.29',
            url:
                'https://biology.pusan.ac.kr/bbs/biology/434/1475220/artclView.do',
            hasAttachment: true,
          ),
          const Notice(
            id: '1471409',
            idNum: 1471409,
            source: 'biology',
            title: '[선발공고] 동계 학부 인턴 모집 안내',
            author: '생명과학과',
            date: '2026.11.04',
            url:
                'https://biology.pusan.ac.kr/bbs/biology/434/1471409/artclView.do',
          ),
        ];

        final noticeRepository = _FakeNoticeRepository(
          preferencesService: prefsService,
          seedNotices: sampleNotices,
        );
        final pushService = PushNotificationService(isFirebaseAvailable: false);
        final settingsRepository = NotificationSettingsRepository(
          pushService: pushService,
          preferencesService: prefsService,
        );
        final interactionController = NoticeInteractionController(
          noticeRepository,
        );

        await tester.pumpWidget(
          PnuNoticeApp(
            noticeRepository: noticeRepository,
            settingsRepository: settingsRepository,
            pushService: pushService,
            interactionController: interactionController,
          ),
        );
        await tester.pumpAndSettle();

        // 상단 생명과학과 탭 및 두 건의 공지 카드 렌더링 확인
        expect(find.widgetWithText(Tab, '생명과학과'), findsOneWidget);
        expect(find.text('국가장학금 1차 신청 안내'), findsOneWidget);
        expect(find.text('동계 학부 인턴 모집 안내'), findsOneWidget);

        // 키워드 검색 필터링 검증
        await tester.tap(find.byTooltip('제목 키워드 검색'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '인턴');
        await tester.pumpAndSettle();

        expect(find.text('국가장학금 1차 신청 안내'), findsNothing);
        expect(find.text('동계 학부 인턴 모집 안내'), findsOneWidget);

        // 검색 닫기 후 북마크 필터 검증
        await tester.tap(find.byTooltip('검색 닫기'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('북마크 저장').first);
        await tester.pumpAndSettle();

        await tester.tap(find.text('북마크 (1)'));
        await tester.pumpAndSettle();
        expect(find.text('국가장학금 1차 신청 안내'), findsOneWidget);
        expect(find.text('동계 학부 인턴 모집 안내'), findsNothing);

        // 우측 상단 톱니바퀴 -> 알림 설정 화면 진입 및 토글 확인
        await tester.tap(find.byTooltip('알림 설정'));
        await tester.pumpAndSettle();

        expect(find.text('알림 설정'), findsOneWidget);
        expect(find.text('전체 공지 알림'), findsOneWidget);
        expect(find.text('장학'), findsOneWidget);
        expect(find.text('수강신청'), findsOneWidget);
        expect(find.text('졸업'), findsOneWidget);
        expect(find.text('모집/인턴'), findsOneWidget);
      },
    );
  });
}
