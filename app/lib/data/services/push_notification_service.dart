import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../core/constants/notice_sources.dart';
import '../../domain/models/notice.dart';

const String kAndroidHighImportanceChannelId = 'pnu_notice_high_importance';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } on Object catch (error) {
    debugPrint('[FCM Background] Firebase 초기화 실패: $error');
  }
}

/// FCM 권한 관리, 토픽 구독/해제, 포그라운드 알림 표시 및 알림 탭 딥링크 스트림 서비스.
class PushNotificationService {
  PushNotificationService({required this.isFirebaseAvailable});

  final bool isFirebaseAvailable;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<Notice> _tapController =
      StreamController<Notice>.broadcast();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  Notice? _pendingInitialNotice;
  bool _initialized = false;

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        kAndroidHighImportanceChannelId,
        '부산대 공지사항 알림',
        description: '부산대학교 학부공지사항 새 글 및 관심 키워드 푸시 알림',
        importance: Importance.max,
      );

  Stream<Notice> get onNotificationTap => _tapController.stream;

  Notice? consumePendingInitialNotice() {
    final pending = _pendingInitialNotice;
    _pendingInitialNotice = null;
    return pending;
  }

  Future<void> initialize() async {
    if (_initialized || !isFirebaseAvailable) {
      return;
    }
    _initialized = true;

    await _initLocalNotifications();

    final messaging = FirebaseMessaging.instance;
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // 1. 앱이 완전히 종료된 상태에서 푸시 알림을 탭해 실행된 경우
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      final parsed = _extractNoticeFromMessage(initialMessage);
      if (parsed != null) {
        _pendingInitialNotice = parsed;
      }
    }

    // 2. 앱이 백그라운드에 있을 때 푸시 알림을 탭한 경우
    _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((
      message,
    ) {
      final parsed = _extractNoticeFromMessage(message);
      if (parsed != null) {
        _tapController.add(parsed);
      }
    });

    // 3. 앱이 포그라운드에 열려 있을 때 알림 수신 (Android 로컬 배너 표시)
    _onMessageSub = FirebaseMessaging.onMessage.listen(_handleForegroundPush);
  }

  Future<void> _initLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        final rawPayload = response.payload;
        if (rawPayload == null || rawPayload.isEmpty) {
          return;
        }
        try {
          final decoded = jsonDecode(rawPayload);
          if (decoded is Map<String, dynamic>) {
            final notice = Notice.fromPushPayload(decoded);
            if (notice.url.isNotEmpty) {
              _tapController.add(notice);
            }
          }
        } on Object catch (error) {
          debugPrint('[LocalNotification] 페이로드 파싱 오류: $error');
        }
      },
    );

    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(_androidChannel);
    }
  }

  Future<void> _handleForegroundPush(RemoteMessage message) async {
    // iOS는 setForegroundNotificationPresentationOptions으로 시스템 배너가 표시됨
    if (kIsWeb || !Platform.isAndroid) {
      return;
    }

    final notification = message.notification;
    final notice = _extractNoticeFromMessage(message);
    final channelName = findNoticeSourceById(notice?.source)?.name ?? '공지알리미';
    final title = notification?.title ?? '[$channelName] 새 게시글';
    final body = notification?.body ?? notice?.title ?? '';
    if (body.isEmpty) {
      return;
    }

    final notificationId = (notice?.idNum != null && notice!.idNum > 0)
        ? notice.idNum
        : message.hashCode;

    await _localNotifications.show(
      notificationId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannel.id,
          _androidChannel.name,
          channelDescription: _androidChannel.description,
          importance: Importance.max,
          priority: Priority.high,
          tag: notice != null ? 'notice_${notice.id}' : null,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  Notice? _extractNoticeFromMessage(RemoteMessage message) {
    if (message.data.isEmpty) {
      return null;
    }
    final notice = Notice.fromPushPayload(message.data);
    if (notice.url.isEmpty) {
      return null;
    }
    return notice;
  }

  Future<AuthorizationStatus> requestPermission() async {
    if (!isFirebaseAvailable) {
      return AuthorizationStatus.notDetermined;
    }

    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();
    }

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return settings.authorizationStatus;
  }

  Future<AuthorizationStatus> getPermissionStatus() async {
    if (!isFirebaseAvailable) {
      return AuthorizationStatus.notDetermined;
    }
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus;
  }

  Future<void> subscribeTopic(String topic) async {
    if (!isFirebaseAvailable) {
      return;
    }
    await FirebaseMessaging.instance.subscribeToTopic(topic);
  }

  Future<void> unsubscribeTopic(String topic) async {
    if (!isFirebaseAvailable) {
      return;
    }
    await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onMessageOpenedSub?.cancel();
    await _tapController.close();
  }
}
