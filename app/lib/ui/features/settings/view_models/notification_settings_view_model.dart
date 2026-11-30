import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notification_settings_repository.dart';
import '../../notices/view_models/tab_layout_controller.dart';

/// 알림 설정 화면 ViewModel: 탭 순서·표시 관리 및 FCM 권한·토픽 구독 상태 관리.
class NotificationSettingsViewModel extends ChangeNotifier {
  NotificationSettingsViewModel({
    required NotificationSettingsRepository repository,
    required TabLayoutController tabLayoutController,
  }) : _repository = repository,
       _tabLayoutController = tabLayoutController {
    _tabLayoutController.addListener(_onTabLayoutChanged);
    _loadInitialState();
  }

  final NotificationSettingsRepository _repository;
  final TabLayoutController _tabLayoutController;

  AuthorizationStatus _permissionStatus = AuthorizationStatus.notDetermined;
  final Set<String> _busyKeys = <String>{};
  String? _lastError;

  bool get isFirebaseAvailable => _repository.isFirebaseAvailable;
  AuthorizationStatus get permissionStatus => _permissionStatus;
  String? get lastError => _lastError;

  /// 사용자 지정 순서가 반영된 전체 채널 목록.
  List<NoticeSource> get orderedSources => _tabLayoutController.orderedSources;

  bool isTabVisible(NoticeSource source) =>
      _tabLayoutController.isTabVisible(source.id);

  bool isBusy(String key) => _busyKeys.contains(key);

  bool isChannelAllEnabled(NoticeSource source) =>
      _repository.isChannelAllEnabled(source);

  bool isKeywordEnabled(NoticeSource source, KeywordTopicOption option) =>
      _repository.isKeywordEnabled(source, option);

  Future<void> reorderTabs(int oldIndex, int newIndex) {
    return _tabLayoutController.reorderTabs(oldIndex, newIndex);
  }

  Future<bool> setTabVisible(NoticeSource source, bool visible) {
    return _tabLayoutController.setTabVisible(source.id, visible);
  }

  void _onTabLayoutChanged() {
    notifyListeners();
  }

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

  @override
  void dispose() {
    _tabLayoutController.removeListener(_onTabLayoutChanged);
    super.dispose();
  }
}
