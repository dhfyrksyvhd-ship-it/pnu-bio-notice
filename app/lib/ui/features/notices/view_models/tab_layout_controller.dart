import 'package:flutter/foundation.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/services/local_preferences_service.dart';

/// 홈 화면 상단 탭바의 표시 순서 및 표시/숨김 상태를 관리하고 영속화하는 컨트롤러.
///
/// 향후 [allSources]에 신규 채널이 추가되면 기존 사용자의 저장된 순서 맨 뒤에
/// 새 채널이 기본 표시 상태로 자동 병합됩니다.
class TabLayoutController extends ChangeNotifier {
  TabLayoutController({
    required List<NoticeSource> allSources,
    required LocalPreferencesService preferencesService,
  }) : _allSources = List<NoticeSource>.unmodifiable(allSources),
       _preferencesService = preferencesService {
    _hydrateFromPreferences();
  }

  final List<NoticeSource> _allSources;
  final LocalPreferencesService _preferencesService;

  late List<NoticeSource> _orderedSources;
  late Set<String> _hiddenIds;

  /// 사용자 지정 순서가 반영된 전체 채널 목록 (숨김 채널 포함, 설정 화면 관리용).
  List<NoticeSource> get orderedSources => _orderedSources;

  /// 숨김 채널이 제외되고 사용자 지정 순서대로 정렬된 홈 화면 표시용 채널 목록.
  List<NoticeSource> get visibleSources => _orderedSources
      .where((source) => !_hiddenIds.contains(source.id))
      .toList(growable: false);

  bool isTabVisible(String sourceId) => !_hiddenIds.contains(sourceId);

  void _hydrateFromPreferences() {
    final sourceMap = <String, NoticeSource>{
      for (final source in _allSources) source.id: source,
    };

    final savedOrder = _preferencesService.getTabOrder();
    final mergedOrder = <NoticeSource>[];
    final seenIds = <String>{};

    // 1. 기존 저장된 순서 우선 반영
    for (final id in savedOrder) {
      final matched = sourceMap[id];
      if (matched != null && seenIds.add(id)) {
        mergedOrder.add(matched);
      }
    }

    // 2. 코드에 새로 추가된 채널은 기존 저장 순서 뒤에 자동으로 추가(기본 표시)
    for (final source in _allSources) {
      if (seenIds.add(source.id)) {
        mergedOrder.add(source);
      }
    }

    final savedHidden = _preferencesService
        .getHiddenTabIds()
        .where(sourceMap.containsKey)
        .toSet();

    // 모든 탭이 숨겨진 비정상 데이터가 있더라도 최소 1개 탭 표시 보장
    if (mergedOrder.isNotEmpty && savedHidden.length >= mergedOrder.length) {
      savedHidden.remove(mergedOrder.first.id);
    }

    _orderedSources = List<NoticeSource>.unmodifiable(mergedOrder);
    _hiddenIds = savedHidden;
  }

  /// `ReorderableListView.onReorder` 인덱스를 받아 순서를 변경하고 저장합니다.
  Future<void> reorderTabs(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _orderedSources.length) {
      return;
    }
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    targetIndex = targetIndex.clamp(0, _orderedSources.length - 1);
    if (oldIndex == targetIndex) {
      return;
    }

    final mutable = List<NoticeSource>.of(_orderedSources);
    final moved = mutable.removeAt(oldIndex);
    mutable.insert(targetIndex, moved);

    _orderedSources = List<NoticeSource>.unmodifiable(mutable);
    notifyListeners();

    await _preferencesService.setTabOrder(
      _orderedSources.map((s) => s.id).toList(growable: false),
    );
  }

  /// 특정 탭의 표시/숨김 상태를 변경합니다.
  ///
  /// 마지막 남은 1개의 표시 탭을 숨기려고 시도하면 변경을 차단하고 `false`를 반환합니다.
  Future<bool> setTabVisible(String sourceId, bool visible) async {
    final currentlyVisible = isTabVisible(sourceId);
    if (currentlyVisible == visible) {
      return true;
    }

    if (!visible) {
      if (visibleSources.length <= 1) {
        return false;
      }
      _hiddenIds = <String>{..._hiddenIds, sourceId};
    } else {
      final updated = Set<String>.of(_hiddenIds)..remove(sourceId);
      _hiddenIds = updated;
    }

    notifyListeners();
    await _preferencesService.setHiddenTabIds(
      _hiddenIds.toList(growable: false),
    );
    return true;
  }
}
