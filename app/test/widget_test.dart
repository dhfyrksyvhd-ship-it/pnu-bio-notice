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
  group('TabLayoutController & LocalPreferencesService tests', () {
    test(
      'merges newly added channels after saved order and enforces min 1 tab',
      () async {
        // 기존 사용자가 ['dc_rescene', 'biology'] 순서만 저장해 둔 상황에서
        // 추후 'sena_rebirth' 채널이 코드에 새로 추가된 시나리오 검증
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
        expect(controller.visibleSources.map((s) => s.id).toList(), <String>[
          'dc_rescene',
          'sena_rebirth',
        ]);

        // 드래그 순서 변경 (맨 뒤 'sena_rebirth'를 맨 앞으로 이동)
        await controller.reorderTabs(2, 0);
        expect(controller.orderedSources.map((s) => s.id).toList(), <String>[
          'sena_rebirth',
          'dc_rescene',
          'biology',
        ]);
        expect(prefsService.getTabOrder(), <String>[
          'sena_rebirth',
          'dc_rescene',
          'biology',
        ]);

        // 'dc_rescene' 숨김 성공 -> 남은 표시 탭 1개('sena_rebirth')
        final hideFirst = await controller.setTabVisible('dc_rescene', false);
        expect(hideFirst, isTrue);
        expect(controller.visibleSources.map((s) => s.id).toList(), <String>[
          'sena_rebirth',
        ]);

        // 마지막 남은 'sena_rebirth' 숨김 시도 -> 차단(false 반환)
        final hideLast = await controller.setTabVisible('sena_rebirth', false);
        expect(hideLast, isFalse);
        expect(controller.visibleSources.map((s) => s.id).toList(), <String>[
          'sena_rebirth',
        ]);
      },
    );

    test('kNoticeSources and theme constants remain valid', () {
      expect(PnuTheme.pnuNavy, const Color(0xFF003876));
      expect(kNoticeSources.length, 3);
    });
  });

  group('PnuNoticeApp dynamic tab management widget tests', () {
    testWidgets(
      'hides tabs safely without RangeError and blocks hiding the last tab with SnackBar',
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

        // 마지막 인덱스(2번 '리센느') 탭 선택 상태에서 설정 진입 (경계 인덱스 테스트)
        await tester.tap(find.widgetWithText(Tab, '리센느'));
        await tester.pumpAndSettle();
        expect(find.text('261130 미나미 플러스 챗'), findsOneWidget);

        await tester.tap(find.byTooltip('알림 설정'));
        await tester.pumpAndSettle();

        expect(find.text('탭 순서 및 표시 관리'), findsOneWidget);
        expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));

        // 탭 관리 카드의 Switch 3개 조회 (생명과학과, 세븐나이츠 리버스, 리센느)
        Finder manageSwitchFor(String id) => find.descendant(
          of: find.byKey(ValueKey<String>('tab_manage_$id')),
          matching: find.byType(Switch),
        );

        // 현재 선택되어 있던 '리센느' 탭과 '생명과학과' 탭을 숨김 -> '세븐나이츠 리버스' 1개만 남음
        await tester.tap(manageSwitchFor('dc_rescene'));
        await tester.pumpAndSettle();
        await tester.tap(manageSwitchFor('biology'));
        await tester.pumpAndSettle();

        // 마지막 남은 '세븐나이츠 리버스' 탭 숨김 시도 -> 차단 및 SnackBar 표시 확인
        await tester.tap(manageSwitchFor('sena_rebirth'));
        await tester.pumpAndSettle();
        expect(find.text('최소 1개의 탭은 표시되어야 합니다.'), findsOneWidget);

        // 뒤로가기 후 홈 화면 복귀 시 RangeError 없이 '세븐나이츠 리버스' 단일 탭만 렌더링되는지 확인
        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(find.widgetWithText(Tab, '생명과학과'), findsNothing);
        expect(find.widgetWithText(Tab, '리센느'), findsNothing);
        expect(find.widgetWithText(Tab, '세븐나이츠 리버스'), findsOneWidget);
        expect(find.text('11월 30일 최신 버전 업데이트 안내'), findsOneWidget);
      },
    );
  });
}
