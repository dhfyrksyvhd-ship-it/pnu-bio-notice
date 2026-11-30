import 'package:firebase_messaging/firebase_messaging.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notification_settings_repository.dart';
import '../view_models/notification_settings_view_model.dart';

/// 우측 상단 톱니바퀴 아이콘으로 진입하는 알림 설정 화면.
/// 채널별 전체 알림(`pnu_bio_all`) 및 관심 키워드별 알림(장학, 수강신청, 졸업, 모집/인턴) 토글을 제공합니다.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({
    super.key,
    required this.sources,
    required this.repository,
  });

  final List<NoticeSource> sources;
  final NotificationSettingsRepository repository;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  late final NotificationSettingsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = NotificationSettingsViewModel(
      sources: widget.sources,
      repository: widget.repository,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _showResultSnackBar(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
          content: Text(message),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('알림 설정')),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: <Widget>[
              _PermissionStatusCard(
                isFirebaseAvailable: _viewModel.isFirebaseAvailable,
                status: _viewModel.permissionStatus,
                onRequestPermission: _viewModel.requestNotificationPermission,
              ),
              const SizedBox(height: 16),
              for (final source in _viewModel.sources) ...<Widget>[
                _ChannelSettingsSection(
                  source: source,
                  viewModel: _viewModel,
                  onToggleAll: (enabled) async {
                    final ok = await _viewModel.toggleChannelAll(
                      source,
                      enabled,
                    );
                    if (ok) {
                      _showResultSnackBar(
                        enabled
                            ? '${source.name} 전체 알림을 구독했습니다 (${source.allTopic}).'
                            : '${source.name} 전체 알림을 해제했습니다.',
                      );
                    } else {
                      _showResultSnackBar(
                        '토픽 설정 변경에 실패했습니다: ${_viewModel.lastError ?? ''}',
                        isError: true,
                      );
                    }
                  },
                  onToggleKeyword: (option, enabled) async {
                    final ok = await _viewModel.toggleKeywordOption(
                      source,
                      option,
                      enabled,
                    );
                    if (ok) {
                      _showResultSnackBar(
                        enabled
                            ? '[${source.name} - ${option.label}] 알림을 구독했습니다.'
                            : '[${source.name} - ${option.label}] 알림을 해제했습니다.',
                      );
                    } else {
                      _showResultSnackBar(
                        '키워드 토픽 변경 실패: ${_viewModel.lastError ?? ''}',
                        isError: true,
                      );
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '• 전체 알림을 켜두면 모든 새 공지사항 알림을 받습니다.\n'
                  '• 특정 분야만 받고 싶다면 전체 알림을 끄고 원하는 관심 키워드만 켜주세요.\n'
                  '• 전체 알림과 키워드 알림이 동시에 켜져 있어도 중복 알림이 하나로 자동 병합됩니다.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PermissionStatusCard extends StatelessWidget {
  const _PermissionStatusCard({
    required this.isFirebaseAvailable,
    required this.status,
    required this.onRequestPermission,
  });

  final bool isFirebaseAvailable;
  final AuthorizationStatus status;
  final VoidCallback onRequestPermission;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bool granted =
        status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;

    final IconData icon;
    final String title;
    final String subtitle;

    if (!isFirebaseAvailable) {
      icon = Icons.info_outline_rounded;
      title = '로컬 미리보기 모드 (Firebase 미연결)';
      subtitle =
          '토글 설정은 기기에 정상 저장되며, google-services.json 배치 후 실제 FCM 토픽과 즉시 연동됩니다.';
    } else if (granted) {
      icon = Icons.notifications_active_rounded;
      title = '푸시 알림 권한 허용됨';
      subtitle = '새 학부공지사항이 등록되면 실시간으로 푸시 알림을 수신합니다.';
    } else {
      icon = Icons.notifications_off_outlined;
      title = '푸시 알림 권한 확인 필요';
      subtitle = '실시간 공지 알림을 받으려면 기기 알림 권한을 허용해 주세요.';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              backgroundColor: granted
                  ? colorScheme.primaryContainer
                  : colorScheme.surfaceContainerHighest,
              child: Icon(
                icon,
                color: granted
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  if (isFirebaseAvailable && !granted) ...<Widget>[
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: onRequestPermission,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('알림 권한 요청하기'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChannelSettingsSection extends StatelessWidget {
  const _ChannelSettingsSection({
    required this.source,
    required this.viewModel,
    required this.onToggleAll,
    required this.onToggleKeyword,
  });

  final NoticeSource source;
  final NotificationSettingsViewModel viewModel;
  final ValueChanged<bool> onToggleAll;
  final void Function(KeywordTopicOption option, bool enabled) onToggleKeyword;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allEnabled = viewModel.isChannelAllEnabled(source);
    final allBusy = viewModel.isBusy('all_${source.id}');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            color: colorScheme.primaryContainer.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${source.name} 알림 채널',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  source.subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SwitchListTile(
            title: const Text(
              '전체 공지 알림',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('모든 신규 공지 수신 (토픽: ${source.allTopic})'),
            value: allEnabled,
            onChanged: allBusy ? null : onToggleAll,
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              source.subOptionsSectionTitle,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (int i = 0; i < source.keywordTopics.length; i++) ...<Widget>[
            Builder(
              builder: (context) {
                final option = source.keywordTopics[i];
                final enabled = viewModel.isKeywordEnabled(source, option);
                final busy = viewModel.isBusy('kw_${source.id}_${option.id}');
                return SwitchListTile(
                  title: Text(option.label),
                  subtitle: Text(
                    '${option.description}\n토픽: ${option.topics.join(", ")}',
                  ),
                  isThreeLine: true,
                  value: enabled,
                  onChanged: busy
                      ? null
                      : (val) => onToggleKeyword(option, val),
                );
              },
            ),
            if (i < source.keywordTopics.length - 1)
              const Divider(height: 1, indent: 16, endIndent: 16),
          ],
        ],
      ),
    );
  }
}
