import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notification_settings_repository.dart';

/// 알림 설정 화면 ViewModel: 권한 상태 조회·요청 및 FCM 토픽 구독/해제 상태 관리.
class NotificationSettingsViewModel extends ChangeNotifier {
  NotificationSettingsViewModel({
    required this.sources,
    required NotificationSettingsRepository repository,
  }) : _repository = repository {
    _loadInitialState();
  }

  final List<NoticeSource> sources;
  final NotificationSettingsRepository _repository;

  AuthorizationStatus _permissionStatus = AuthorizationStatus.notDetermined;
  final Set<String> _busyKeys = <String>{};
  String? _lastError;

  bool get isFirebaseAvailable => _repository.isFirebaseAvailable;
  AuthorizationStatus get permissionStatus => _permissionStatus;
  String? get lastError => _lastError;

  bool isBusy(String key) => _busyKeys.contains(key);

  bool isChannelAllEnabled(NoticeSource source) =>
      _repository.isChannelAllEnabled(source);

  bool isKeywordEnabled(NoticeSource source, KeywordTopicOption option) =>
      _repository.isKeywordEnabled(source, option);

  Future<void> _loadInitialState() async {
    _permissionStatus = await _repository.getPermissionStatus();
    notifyListeners();
  }

  Future<void> requestNotificationPermission() async {
    _permissionStatus = await _repository.requestPermission();
    notifyListeners();
  }

  Future<bool> toggleChannelAll(NoticeSource source, bool enabled) async {
    final busyKey = 'all_${source.id}';
    if (_busyKeys.contains(busyKey)) {
      return false;
    }

    _busyKeys.add(busyKey);
    _lastError = null;
    notifyListeners();

    try {
      await _repository.setChannelAllEnabled(source, enabled);
      return true;
    } on Object catch (error) {
      _lastError = error.toString();
      return false;
    } finally {
      _busyKeys.remove(busyKey);
      notifyListeners();
    }
  }

  Future<bool> toggleKeywordOption(
    NoticeSource source,
    KeywordTopicOption option,
    bool enabled,
  ) async {
    final busyKey = 'kw_${source.id}_${option.id}';
    if (_busyKeys.contains(busyKey)) {
      return false;
    }

    _busyKeys.add(busyKey);
    _lastError = null;
    notifyListeners();

    try {
      await _repository.setKeywordOptionEnabled(source, option, enabled);
      return true;
    } on Object catch (error) {
      _lastError = error.toString();
      return false;
    } finally {
      _busyKeys.remove(busyKey);
      notifyListeners();
    }
  }
}
