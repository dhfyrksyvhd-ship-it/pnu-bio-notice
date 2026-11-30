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
    test(
      'extracts categoryTag, displayTitle, and storageKey across sources',
      () {
        final dcNotice =
            Notice.fromFirestore('dc_rescene_1060636', <String, dynamic>{
              'id': '1060636',
              'id_num': 1060636,
              'source': 'dc_rescene',
              'title': '[센💕] 261130 미나미 플러스 챗',
              'author': '악천몽',
              'date': '2026.11.30',
              'url': 'https://m.dcinside.com/board/rescene1/1060636',
            });

        expect(dcNotice.categoryTag, '센💕');
        expect(dcNotice.displayTitle, '261130 미나미 플러스 챗');
        expect(dcNotice.storageKey, 'dc_rescene_1060636');
      },
    );

    test('kNoticeSources contains biology, sena_rebirth, and dc_rescene', () {
      expect(PnuTheme.pnuNavy, const Color(0xFF003876));
      expect(kNoticeSources.map((s) => s.id).toList(), <String>[
        'biology',
        'sena_rebirth',
        'dc_rescene',
      ]);
      final dc = findNoticeSourceById('dc_rescene')!;
      expect(dc.name, '리센느');
      expect(dc.allTopic, 'dc_rescene_all');
      expect(dc.keywordTopics.map((k) => k.label).toList(), <String>[
        '센💕',
        '정보/기사',
      ]);
    });
  });

  group('PnuNoticeApp multi-tab widget integration tests', () {
    testWidgets(
      'renders 알림 title, 3 channel tabs, switches to 리센느, and shows settings toggles',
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
            id: '1060636',
            idNum: 1060636,
            source: 'dc_rescene',
            title: '[센💕] 261130 미나미 플러스 챗',
            author: '악천몽',
            date: '2026.11.30',
            url: 'https://m.dcinside.com/board/rescene1/1060636',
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

        // 상단 앱 타이틀 '알림' 및 3개 탭 표시 확인
        expect(find.text('알림'), findsOneWidget);
        expect(find.widgetWithText(Tab, '생명과학과'), findsOneWidget);
        expect(find.widgetWithText(Tab, '세븐나이츠 리버스'), findsOneWidget);
        expect(find.widgetWithText(Tab, '리센느'), findsOneWidget);

        // 리센느 탭 전환 후 게시글 렌더링 확인
        await tester.tap(find.widgetWithText(Tab, '리센느'));
        await tester.pumpAndSettle();
        expect(find.text('261130 미나미 플러스 챗'), findsOneWidget);

        // 알림 설정 화면 진입 후 리센느 탭별 토글 확인
        await tester.tap(find.byTooltip('알림 설정'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('정보/기사'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('리센느 알림 채널'), findsOneWidget);
        expect(find.text('센💕'), findsOneWidget);
        expect(find.text('정보/기사'), findsOneWidget);
      },
    );
  });
}
