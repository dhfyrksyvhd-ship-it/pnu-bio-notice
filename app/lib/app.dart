import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'core/theme/pnu_theme.dart';
import 'data/repositories/notice_repository.dart';
import 'data/repositories/notification_settings_repository.dart';
import 'data/services/push_notification_service.dart';
import 'domain/models/notice.dart';
import 'ui/features/detail/views/notice_detail_screen.dart';
import 'ui/features/notices/view_models/notice_interaction_controller.dart';
import 'ui/features/notices/view_models/tab_layout_controller.dart';
import 'ui/features/notices/views/home_screen.dart';
import 'ui/features/settings/views/notification_settings_screen.dart';

class PnuNoticeApp extends StatefulWidget {
  const PnuNoticeApp({
    super.key,
    required this.noticeRepository,
    required this.settingsRepository,
    required this.pushService,
    required this.interactionController,
    required this.tabLayoutController,
  });

  final NoticeRepository noticeRepository;
  final NotificationSettingsRepository settingsRepository;
  final PushNotificationService pushService;
  final NoticeInteractionController interactionController;
  final TabLayoutController tabLayoutController;

  @override
  State<PnuNoticeApp> createState() => _PnuNoticeAppState();
}

class _PnuNoticeAppState extends State<PnuNoticeApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Notice>? _pushTapSub;

  @override
  void initState() {
    super.initState();
    _pushTapSub = widget.pushService.onNotificationTap.listen(_openNotice);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initialNotice = widget.pushService.consumePendingInitialNotice();
      if (initialNotice != null) {
        _openNotice(initialNotice);
      }
    });
  }

  @override
  void dispose() {
    _pushTapSub?.cancel();
    super.dispose();
  }

  void _openNotice(Notice notice) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      return;
    }
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => NoticeDetailScreen(
          notice: notice,
          interactionController: widget.interactionController,
        ),
      ),
    );
  }

  void _openSettings() {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      return;
    }
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationSettingsScreen(
          repository: widget.settingsRepository,
          tabLayoutController: widget.tabLayoutController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '알림',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: PnuTheme.light(),
      darkTheme: PnuTheme.dark(),
      themeMode: ThemeMode.system,
      home: HomeScreen(
        tabLayoutController: widget.tabLayoutController,
        noticeRepository: widget.noticeRepository,
        interactionController: widget.interactionController,
        onOpenNotice: _openNotice,
        onOpenSettings: _openSettings,
      ),
    );
  }
}
