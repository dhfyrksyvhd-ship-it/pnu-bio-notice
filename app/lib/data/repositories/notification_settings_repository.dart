import 'package:firebase_messaging/firebase_messaging.dart';

import '../../core/constants/notice_sources.dart';
import '../services/local_preferences_service.dart';
import '../services/push_notification_service.dart';

/// 최초 실행 시 기본 토픽(`pnu_bio_all`) 자동 구독 및 설정 화면의 토글 상태를 동기화하는 리포지토리.
class NotificationSettingsRepository {
  NotificationSettingsRepository({
    required PushNotificationService pushService,
    required LocalPreferencesService preferencesService,
  }) : _pushService = pushService,
       _preferencesService = preferencesService;

  final PushNotificationService _pushService;
  final LocalPreferencesService _preferencesService;

  bool get isFirebaseAvailable => _pushService.isFirebaseAvailable;

  /// 앱 최초 실행 시 알림 권한을 요청하고 기본 채널(`pnu_bio_all`)을 자동 구독합니다.
  Future<void> ensureFirstLaunchSubscriptions(
    List<NoticeSource> sources,
  ) async {
    await _pushService.requestPermission();

    for (final source in sources) {
      if (_preferencesService.isInitialTopicSetupDone(source.id)) {
        continue;
      }

      if (source.defaultAllSubscribed) {
        await _preferencesService.setChannelAllEnabled(source.id, true);
        if (_pushService.isFirebaseAvailable) {
          await _pushService.subscribeTopic(source.allTopic);
          await _preferencesService.markInitialTopicSetupDone(source.id);
        }
      } else {
        await _preferencesService.setChannelAllEnabled(source.id, false);
        await _preferencesService.markInitialTopicSetupDone(source.id);
      }
    }
  }

  Future<AuthorizationStatus> getPermissionStatus() {
    return _pushService.getPermissionStatus();
  }

  Future<AuthorizationStatus> requestPermission() {
    return _pushService.requestPermission();
  }

  bool isChannelAllEnabled(NoticeSource source) {
    return _preferencesService.isChannelAllEnabled(
      source.id,
      defaultValue: source.defaultAllSubscribed,
    );
  }

  bool isKeywordEnabled(NoticeSource source, KeywordTopicOption option) {
    return _preferencesService.isKeywordTopicEnabled(source.id, option.id);
  }

  Future<void> setChannelAllEnabled(NoticeSource source, bool enabled) async {
    if (enabled) {
      await _pushService.subscribeTopic(source.allTopic);
    } else {
      await _pushService.unsubscribeTopic(source.allTopic);
    }
    await _preferencesService.setChannelAllEnabled(source.id, enabled);
    await _preferencesService.markInitialTopicSetupDone(source.id);
  }

  Future<void> setKeywordOptionEnabled(
    NoticeSource source,
    KeywordTopicOption option,
    bool enabled,
  ) async {
    for (final topic in option.topics) {
      if (enabled) {
        await _pushService.subscribeTopic(topic);
      } else {
        await _pushService.unsubscribeTopic(topic);
      }
    }
    await _preferencesService.setKeywordTopicEnabled(
      source.id,
      option.id,
      enabled,
    );
  }
}
