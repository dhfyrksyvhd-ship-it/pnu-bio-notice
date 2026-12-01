import 'package:shared_preferences/shared_preferences.dart';

/// 읽은 공지, 북마크(즐겨찾기), 탭 표시 순서·숨김 목록, 알림 토픽 상태를 영속화하는 로컬 저장소 래퍼.
class LocalPreferencesService {
  LocalPreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _readNoticesKey = 'pnu_read_notice_keys_v1';
  static const String _bookmarkedNoticesKey = 'pnu_bookmarked_notice_keys_v1';
  static const String _tabOrderKey = 'pnu_tab_order_ids_v1';
  static const String _hiddenTabIdsKey = 'pnu_hidden_tab_ids_v1';

  static String _initDoneKey(String sourceId) => 'pnu_fcm_init_done_$sourceId';
  static String _channelAllKey(String sourceId) =>
      'pnu_fcm_all_enabled_$sourceId';
  static String _keywordOptionKey(String sourceId, String optionId) =>
      'pnu_fcm_kw_${sourceId}_$optionId';

  Set<String> getReadNoticeKeys() {
    final list = _prefs.getStringList(_readNoticesKey) ?? const <String>[];
    return Set<String>.from(list);
  }

  Future<Set<String>> markNoticeAsRead(String storageKey) async {
    final updated = getReadNoticeKeys();
    if (updated.add(storageKey)) {
      await _prefs.setStringList(
        _readNoticesKey,
        updated.toList(growable: false),
      );
    }
    return updated;
  }

  /// 여러 게시글 키를 단 한 번의 `SharedPreferences` 쓰기로 일괄 읽음 저장합니다.
  Future<Set<String>> markNoticesAsReadBatch(
    Iterable<String> storageKeys,
  ) async {
    final updated = getReadNoticeKeys();
    final beforeLength = updated.length;
    updated.addAll(storageKeys);
    if (updated.length != beforeLength) {
      await _prefs.setStringList(
        _readNoticesKey,
        updated.toList(growable: false),
      );
    }
    return updated;
  }

  Set<String> getBookmarkedKeys() {
    final list =
        _prefs.getStringList(_bookmarkedNoticesKey) ?? const <String>[];
    return Set<String>.from(list);
  }

  Future<Set<String>> toggleBookmark(String storageKey) async {
    final updated = getBookmarkedKeys();
    if (!updated.remove(storageKey)) {
      updated.add(storageKey);
    }
    await _prefs.setStringList(
      _bookmarkedNoticesKey,
      updated.toList(growable: false),
    );
    return updated;
  }

  /// 저장된 탭 표시 순서(`source.id` 리스트)를 반환합니다.
  List<String> getTabOrder() {
    final raw = _prefs.getStringList(_tabOrderKey);
    if (raw == null) {
      return const <String>[];
    }
    return List<String>.unmodifiable(raw);
  }

  /// 탭 표시 순서(`source.id` 리스트)를 영구 저장합니다.
  Future<void> setTabOrder(List<String> orderedSourceIds) async {
    final deduplicated = <String>[];
    final seen = <String>{};
    for (final id in orderedSourceIds) {
      if (seen.add(id)) {
        deduplicated.add(id);
      }
    }
    await _prefs.setStringList(_tabOrderKey, deduplicated);
  }

  /// 숨김 처리된 탭 ID(`source.id` 리스트)를 반환합니다.
  List<String> getHiddenTabIds() {
    final raw = _prefs.getStringList(_hiddenTabIdsKey);
    if (raw == null) {
      return const <String>[];
    }
    return List<String>.unmodifiable(raw);
  }

  /// 숨김 처리된 탭 ID(`source.id` 리스트)를 영구 저장합니다.
  Future<void> setHiddenTabIds(List<String> hiddenSourceIds) async {
    final deduplicated = <String>[];
    final seen = <String>{};
    for (final id in hiddenSourceIds) {
      if (seen.add(id)) {
        deduplicated.add(id);
      }
    }
    await _prefs.setStringList(_hiddenTabIdsKey, deduplicated);
  }

  bool isInitialTopicSetupDone(String sourceId) {
    return _prefs.getBool(_initDoneKey(sourceId)) ?? false;
  }

  Future<void> markInitialTopicSetupDone(String sourceId) async {
    await _prefs.setBool(_initDoneKey(sourceId), true);
  }

  bool isChannelAllEnabled(String sourceId, {required bool defaultValue}) {
    return _prefs.getBool(_channelAllKey(sourceId)) ?? defaultValue;
  }

  Future<void> setChannelAllEnabled(String sourceId, bool enabled) async {
    await _prefs.setBool(_channelAllKey(sourceId), enabled);
  }

  bool isKeywordTopicEnabled(String sourceId, String optionId) {
    return _prefs.getBool(_keywordOptionKey(sourceId, optionId)) ?? false;
  }

  Future<void> setKeywordTopicEnabled(
    String sourceId,
    String optionId,
    bool enabled,
  ) async {
    await _prefs.setBool(_keywordOptionKey(sourceId, optionId), enabled);
  }
}
