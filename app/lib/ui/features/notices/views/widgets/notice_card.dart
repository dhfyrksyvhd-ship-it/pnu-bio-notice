// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../../../core/theme/pnu_theme.dart';
import '../../../../../domain/models/notice.dart';

/// 개별 공지사항 카드 위젯.
///
/// 탭 전환 시 GPU 오프스크린 버퍼(`saveLayer`) 비용을 유발하는 `Opacity`/`AnimatedOpacity` 대신
/// 텍스트·아이콘 컬러 알파값과 `RepaintBoundary`를 사용해 60fps+ 스와이프 성능을 보장합니다.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.notice,
    required this.isRead,
    required this.isBookmarked,
    required this.isNew,
    required this.onTap,
    required this.onToggleBookmark,
  });

  final Notice notice;
  final bool isRead;
  final bool isBookmarked;
  final bool isNew;
  final VoidCallback onTap;
  final VoidCallback onToggleBookmark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final category = notice.categoryTag;

    final titleColor = isRead
        ? colorScheme.onSurface.withValues(alpha: 0.48)
        : colorScheme.onSurface;
    final metaColor = isRead
        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.52)
        : colorScheme.onSurfaceVariant;
    final badgeBgAlpha = isRead ? 0.35 : 0.65;
    final badgeTextAlpha = isRead ? 0.55 : 1.0;

    return RepaintBoundary(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (!isRead)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 2),
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (isNew)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: isRead
                                    ? PnuTheme.newBadgeRed.withValues(
                                        alpha: 0.5,
                                      )
                                    : PnuTheme.newBadgeRed,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(6),
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                child: Text(
                                  'NEW',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ),
                          if (category != null && category.isNotEmpty)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer.withValues(
                                  alpha: badgeBgAlpha,
                                ),
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(6),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                child: Text(
                                  category,
                                  style: TextStyle(
                                    color: colorScheme.onPrimaryContainer
                                        .withValues(alpha: badgeTextAlpha),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          if (notice.hasAttachment)
                            Icon(
                              Icons.attach_file_rounded,
                              size: 15,
                              color: metaColor,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        notice.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15.5,
                          height: 1.38,
                          fontWeight: isRead
                              ? FontWeight.w400
                              : FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: metaColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            notice.date.isNotEmpty ? notice.date : '-',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: metaColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('·', style: TextStyle(color: metaColor)),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              notice.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: metaColor,
                              ),
                            ),
                          ),
                          if (isRead) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              '읽음',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.outline.withValues(
                                  alpha: 0.75,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: isBookmarked ? '북마크 해제' : '북마크 저장',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleBookmark,
                  icon: Icon(
                    isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: isBookmarked
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
