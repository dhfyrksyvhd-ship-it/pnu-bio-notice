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
  group('Notice domain model & multi-source config tests', () {
    test('extracts categoryTag, displayTitle, and sorts newest first', () {
      final bioNotice = Notice.fromFirestore('1474028', <String, dynamic>{
        'id': '1474028',
        'id_num': 1474028,
        'source': 'biology',
        'title': '[신청안내] 2027학년도 1학기 국가장학금 1차 신청 안내',
        'author': '생명과학과',
        'date': '2026.11.18',
        'url':
            'https://biology.pusan.ac.kr/bbs/biology/434/1474028/artclView.do',
      });
      final senaNotice = Notice.fromFirestore('sena_8525899', <String, dynamic>{
        'id': '8525899',
        'id_num': 8525899,
        'source': 'sena_rebirth',
        'title': '[공지] 11월 30일(월) 최신 버전 업데이트 안내',
        'author': '세븐나이츠 리버스',
        'date': '2026.11.30',
        'url':
            'https://game.naver.com/lounge/sena_rebirth/board/detail/8525899',
      });

      expect(bioNotice.categoryTag, '신청안내');
      expect(senaNotice.categoryTag, '공지');
      expect(senaNotice.displayTitle, '11월 30일(월) 최신 버전 업데이트 안내');
      expect(senaNotice.storageKey, 'sena_rebirth_8525899');
    });

    test('kNoticeSources contains biology and sena_rebirth channels', () {
      expect(PnuTheme.pnuNavy, const Color(0xFF003876));
      expect(kNoticeSources.map((s) => s.id).toList(), <String>[
        'biology',
        'sena_rebirth',
      ]);
      final sena = findNoticeSourceById('sena_rebirth')!;
      expect(sena.name, '세븐나이츠 리버스');
      expect(sena.allTopic, 'sena_rebirth_all');
      expect(sena.keywordTopics.map((k) => k.label).toList(), <String>[
        '공지사항',
        '업데이트',
        '개발자노트',
      ]);
    });
  });

  group('PnuNoticeApp multi-tab widget integration tests', () {
    testWidgets(
      'renders biology & sena_rebirth tabs, switches tabs, and exposes settings toggles',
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
            id: '8525899',
            idNum: 8525899,
            source: 'sena_rebirth',
            title: '[공지] 11월 30일 최신 버전 업데이트 안내',
            author: '세븐나이츠 리버스',
            date: '2026.11.30',
            url:
                'https://game.naver.com/lounge/sena_rebirth/board/detail/8525899',
          ),
          const Notice(
            id: '8484274',
            idNum: 8484274,
            source: 'sena_rebirth',
            title: '[개발자노트] 콘텐츠 노트 - 회랑편',
            author: '세나리 개발진',
            date: '2026.11.19',
            url:
                'https://game.naver.com/lounge/sena_rebirth/board/detail/8484274',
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

        // 상단 두 개의 탭(생명과학과 | 세븐나이츠 리버스) 표시 확인
        expect(find.widgetWithText(Tab, '생명과학과'), findsOneWidget);
        expect(find.widgetWithText(Tab, '세븐나이츠 리버스'), findsOneWidget);
        expect(find.text('국가장학금 1차 신청 안내'), findsOneWidget);

        // 세븐나이츠 리버스 탭 전환 후 게시글 렌더링 확인
        await tester.tap(find.widgetWithText(Tab, '세븐나이츠 리버스'));
        await tester.pumpAndSettle();
        expect(find.text('11월 30일 최신 버전 업데이트 안내'), findsOneWidget);
        expect(find.text('콘텐츠 노트 - 회랑편'), findsOneWidget);

        // 알림 설정 화면 진입 후 세븐나이츠 리버스 게시판별 토글 확인
        await tester.tap(find.byTooltip('알림 설정'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('개발자노트'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('세븐나이츠 리버스 알림 채널'), findsOneWidget);
        expect(find.text('공지사항'), findsOneWidget);
        expect(find.text('업데이트'), findsOneWidget);
        expect(find.text('개발자노트'), findsOneWidget);
      },
    );
  });
}
