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
import 'package:pnu_bio_notice/ui/features/notices/view_models/tab_layout_controller.dart';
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
  group('TabLayoutController & batch mark-as-read unit tests', () {
    test(
      'merges newly added channels after saved order and enforces min 1 tab',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'pnu_tab_order_ids_v1': <String>['dc_rescene', 'biology'],
          'pnu_hidden_tab_ids_v1': <String>['biology'],
        });
        final prefs = await SharedPreferences.getInstance();
        final prefsService = LocalPreferencesService(prefs);

        final controller = TabLayoutController(
          allSources: kNoticeSources,
          preferencesService: prefsService,
        );

        expect(controller.orderedSources.map((s) => s.id).toList(), <String>[
          'dc_rescene',
          'biology',
          'sena_rebirth',
        ]);

        await controller.reorderTabs(2, 0);
        expect(controller.orderedSources.map((s) => s.id).toList(), <String>[
          'sena_rebirth',
          'dc_rescene',
          'biology',
        ]);

        final hideFirst = await controller.setTabVisible('dc_rescene', false);
        expect(hideFirst, isTrue);

        final hideLast = await controller.setTabVisible('sena_rebirth', false);
        expect(hideLast, isFalse);
      },
    );

    test('batch markNoticesAsReadBatch persists all keys at once', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final prefsService = LocalPreferencesService(prefs);

      final result = await prefsService.markNoticesAsReadBatch(<String>[
        'biology_1',
        'biology_2',
        'biology_3',
      ]);

      expect(result.length, 3);
      expect(prefsService.getReadNoticeKeys().contains('biology_2'), isTrue);
      expect(PnuTheme.pnuNavy, const Color(0xFF003876));
    });
  });

  group('Pagination, mark-all-read, and tab management widget tests', () {
    testWidgets(
      'paginates 15 items per page, preserves page across tabs, and marks only current tab as read',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final prefsService = LocalPreferencesService(prefs);

        // 생명과학과 22개(2페이지 분량) + 세븐나이츠 리버스 2개 시드 데이터 생성
        final sampleNotices = <Notice>[
          for (int i = 1; i <= 22; i++)
            Notice(
              id: '${1500000 - i}',
              idNum: 1500000 - i,
              source: 'biology',
              title: '[학사] 생명과학 공지 테스트 $i번',
              author: '생명과학과',
              date: '2026.12.01',
              url:
                  'https://biology.pusan.ac.kr/bbs/biology/434/${1500000 - i}/artclView.do',
            ),
          Notice(
            id: '8525899',
            idNum: 8525899,
            source: 'sena_rebirth',
            title: '[공지] 세븐나이츠 업데이트 안내',
            author: '세븐나이츠 리버스',
            date: '2026.12.01',
            url:
                'https://game.naver.com/lounge/sena_rebirth/board/detail/8525899',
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
        final tabLayoutController = TabLayoutController(
          allSources: kNoticeSources,
          preferencesService: prefsService,
        );

        await tester.pumpWidget(
          PnuNoticeApp(
            noticeRepository: noticeRepository,
            settingsRepository: settingsRepository,
            pushService: pushService,
            interactionController: interactionController,
            tabLayoutController: tabLayoutController,
          ),
        );
        await tester.pumpAndSettle();

        // 1페이지에는 1번 글이 보이고 16번 글은 보이지 않아야 함 (최대 15개 제한)
        expect(find.text('생명과학 공지 테스트 1번'), findsOneWidget);
        expect(find.text('생명과학 공지 테스트 16번'), findsNothing);

        // 목록 맨 아래 페이지네이션 바로 스크롤 후 2페이지('2') 버튼 탭
        final bioListScrollable = find.descendant(
          of: find.byKey(const PageStorageKey<String>('scroll_biology')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byTooltip('다음 페이지'),
          350,
          scrollable: bioListScrollable,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('2'));
        await tester.pumpAndSettle();

        // 2페이지로 전환되고 스크롤이 맨 위(0)로 올라가 16번 글이 즉시 표시됨
        expect(find.text('생명과학 공지 테스트 16번'), findsOneWidget);
        expect(find.text('생명과학 공지 테스트 1번'), findsNothing);

        // 다른 탭('세븐나이츠 리버스')으로 이동했다 돌아와도 '생명과학과' 2페이지 상태 유지 확인
        await tester.tap(find.widgetWithText(Tab, '세븐나이츠 리버스'));
        await tester.pumpAndSettle();
        expect(find.text('세븐나이츠 업데이트 안내'), findsOneWidget);

        await tester.tap(find.widgetWithText(Tab, '생명과학과'));
        await tester.pumpAndSettle();
        expect(find.text('생명과학 공지 테스트 16번'), findsOneWidget);

        // 현재 탭('생명과학과')에서 '모두 읽음' 실행 -> 생명과학과 22개만 읽음 처리되고 세븐나이츠는 안 읽음 유지
        await tester.tap(find.text('모두 읽음'));
        await tester.pumpAndSettle();
        expect(find.text('현재 탭의 글을 모두 읽음 처리했습니다.'), findsOneWidget);
        expect(interactionController.isRead(sampleNotices.first), isTrue);
        expect(interactionController.isRead(sampleNotices.last), isFalse);

        // 이미 모두 읽은 상태에서 다시 누르면 안내 메시지 표시
        await tester.tap(find.text('모두 읽음'));
        await tester.pumpAndSettle();
        expect(find.text('읽지 않은 글이 없습니다.'), findsOneWidget);
      },
    );
  });
}
