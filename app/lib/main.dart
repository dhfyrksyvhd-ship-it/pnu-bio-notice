import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/constants/notice_sources.dart';
import 'data/repositories/notice_repository.dart';
import 'data/repositories/notification_settings_repository.dart';
import 'data/services/firebase_bootstrap.dart';
import 'data/services/firestore_notice_service.dart';
import 'data/services/local_preferences_service.dart';
import 'data/services/push_notification_service.dart';
import 'ui/features/notices/view_models/notice_interaction_controller.dart';
import 'ui/features/notices/view_models/tab_layout_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final sharedPrefs = await SharedPreferences.getInstance();
  final localPrefsService = LocalPreferencesService(sharedPrefs);

  final firebaseStatus = await FirebaseBootstrapService.initialize();
  if (firebaseStatus.isAvailable) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  final pushService = PushNotificationService(
    isFirebaseAvailable: firebaseStatus.isAvailable,
  );
  await pushService.initialize();

  final noticeRepository = NoticeRepository(
    isFirebaseAvailable: firebaseStatus.isAvailable,
    firestoreService: FirestoreNoticeService(),
    preferencesService: localPrefsService,
  );

  final settingsRepository = NotificationSettingsRepository(
    pushService: pushService,
    preferencesService: localPrefsService,
  );

  final interactionController = NoticeInteractionController(noticeRepository);
  final tabLayoutController = TabLayoutController(
    allSources: kNoticeSources,
    preferencesService: localPrefsService,
  );

  runApp(
    PnuNoticeApp(
      noticeRepository: noticeRepository,
      settingsRepository: settingsRepository,
      pushService: pushService,
      interactionController: interactionController,
      tabLayoutController: tabLayoutController,
    ),
  );

  // 첫 화면 렌더링 직후 알림 권한 요청 및 기본 토픽 자동 구독 실행
  unawaited(settingsRepository.ensureFirstLaunchSubscriptions(kNoticeSources));
}
