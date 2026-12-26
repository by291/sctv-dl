import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/features/search/pinyin_matcher.dart';
import 'package:sctv_mobile/features/search/quick_jump_engine.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../../app/routes.dart';
import 'search_controller.dart';

/// Full-screen zero-network Quick Jump search supporting Chinese titles,
/// pinyin initials, Sichuan polyphones, natural date intent, and deduplicated
/// cross-source result groups.
class SearchScreen extends ConsumerStatefulWidget {
  /// Creates a [SearchScreen].
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _applyQueryText(String nextQuery) {
    _textController.value = TextEditingValue(
      text: nextQuery,
      selection: TextSelection.collapsed(offset: nextQuery.length),
    );
    ref.read(searchControllerProvider.notifier).setQuery(nextQuery);
  }

  void _handleItemTap(QuickJumpItem item) {
    if (!item.playable) {
      showAdaptiveFeedback(context, message: '该条内容暂无可用视频');
      return;
    }

    switch (item.action) {
      case OpenProgrammeAction(:final programme):
        context.push(SctvRoutes.watch(programmeId: programme.id));
      case OpenDateAction(:final programmeId, :final isoDate):
        context.push(
          SctvRoutes.watch(
            programmeId: programmeId,
            dateFallback: isoDate,
          ),
        );
      case PlayClipAction(:final programmeId, :final dateId, :final videoId):
        context.push(
          SctvRoutes.watch(
            programmeId: programmeId,
            dateId: dateId,
            videoId: videoId,
          ),
        );
      case ResumeHistoryAction(:final entry):
        context.push(
          SctvRoutes.watch(
            programmeId: entry.programmeId,
            dateId: entry.dateId,
            videoId: entry.contentId,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final isZeroQuery = state.query.trim().isEmpty;
    final hasDateJumpGroup = state.result.groups
        .any((group) => group.kind == QuickJumpGroupKind.dateJump);
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    return Scaffold(
      body: Column(
        children: <Widget>[
          _SearchTopBar(
            controller: _textController,
            focusNode: _focusNode,
            showClear: state.query.isNotEmpty,
            onBack: () {
              if (context.canPop()) {
                context.pop();
              }
            },
            onChanged: (value) =>
                ref.read(searchControllerProvider.notifier).setQuery(value),
            onClear: () {
              _applyQueryText('');
              _focusNode.requestFocus();
            },
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: adaptiveScrollPhysics(context),
              padding: EdgeInsets.fromLTRB(16, 8, 16, bottomClearance),
              children: <Widget>[
                if (isZeroQuery) ...<Widget>[
                  _QuickDateChipStrip(
                    chips: QuickJumpSearchController.quickDateChips,
                    onTapChip: _applyQueryText,
                  ),
                  const SizedBox(height: 16),
                ],
                if (!isZeroQuery &&
                    state.result.parsedQuery.dateIntent != null &&
                    hasDateJumpGroup) ...<Widget>[
                  const _DateFallbackNotice(),
                  const SizedBox(height: 12),
                ],
                if (state.result.isEmpty && !state.isLoadingProgrammes)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: StateMessageView(
                      icon: isCupertinoPlatform(context)
                          ? CupertinoIcons.search
                          : Icons.search_off_rounded,
                      title: isZeroQuery ? '输入关键词开始搜索' : '未找到匹配结果',
                      message: isZeroQuery
                          ? '支持节目名、拼音首字母或日期快捷跳转'
                          : '试试拼音首字母（如 xwlb）、完整日期（如 2025-10-01）或「昨天」',
                    ),
                  )
                else
                  for (final group in state.result.groups) ...<Widget>[
                    _ResultGroupSection(
                      group: group,
                      onTapItem: _handleItemTap,
                    ),
                    const SizedBox(height: 18),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchTopBar extends StatelessWidget {
  const _SearchTopBar({
    required this.controller,
    required this.focusNode,
    required this.showClear,
    required this.onBack,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool showClear;
  final VoidCallback onBack;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
        child: Row(
          children: <Widget>[
            if (isCupertino)
              Semantics(
                button: true,
                label: '返回',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(40, 40),
                  onPressed: onBack,
                  child: Icon(
                    CupertinoIcons.back,
                    color: colorScheme.onSurface,
                  ),
                ),
              )
            else
              IconButton(
                tooltip: '返回',
                onPressed: onBack,
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: colorScheme.onSurface,
                ),
              ),
            Expanded(
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: extraColors.subtleSurface,
                  borderRadius: BorderRadius.circular(21),
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: '搜索节目、拼音或日期 (xwlb)…',
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    prefixIcon: Icon(
                      isCupertino ? CupertinoIcons.search : Icons.search_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    suffixIcon: showClear
                        ? (isCupertino
                            ? Semantics(
                                button: true,
                                label: '清空',
                                child: CupertinoButton(
                                  key: const ValueKey<String>(
                                    'search-clear-button',
                                  ),
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(36, 36),
                                  onPressed: onClear,
                                  child: Icon(
                                    CupertinoIcons.clear_circled_solid,
                                    size: 18,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : IconButton(
                                key: const ValueKey<String>(
                                  'search-clear-button',
                                ),
                                tooltip: '清空',
                                onPressed: onClear,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ))
                        : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickDateChipStrip extends StatelessWidget {
  const _QuickDateChipStrip({
    required this.chips,
    required this.onTapChip,
  });

  final List<String> chips;
  final ValueChanged<String> onTapChip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '快捷日期',
          style: theme.textTheme.labelLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: chips
              .map(
                (label) => AdaptivePressCard(
                  onTap: () => onTapChip(label),
                  borderRadius: BorderRadius.circular(20),
                  color: extraColors.subtleSurface,
                  semanticLabel: '按日期搜索$label',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          isCupertino
                              ? CupertinoIcons.calendar
                              : Icons.calendar_today_rounded,
                          size: 13,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _DateFallbackNotice extends StatelessWidget {
  const _DateFallbackNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isCupertinoPlatform(context)
                ? CupertinoIcons.info
                : Icons.info_outline_rounded,
            size: 16,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '若当日无播出，将自动跳转至最近一期节目',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultGroupSection extends StatelessWidget {
  const _ResultGroupSection({
    required this.group,
    required this.onTapItem,
  });

  final QuickJumpGroup group;
  final ValueChanged<QuickJumpItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            group.title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Column(
              children: <Widget>[
                for (var i = 0; i < group.items.length; i++) ...<Widget>[
                  _QuickJumpRow(
                    item: group.items[i],
                    onTap: () => onTapItem(group.items[i]),
                  ),
                  if (i < group.items.length - 1)
                    const Divider(height: 1, indent: 14, endIndent: 14),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickJumpRow extends StatelessWidget {
  const _QuickJumpRow({
    required this.item,
    required this.onTap,
  });

  final QuickJumpItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final isCupertino = isCupertinoPlatform(context);
    final isDateJump = item.kind == QuickJumpGroupKind.dateJump;
    final isDark = theme.brightness == Brightness.dark;
    final muted = !item.playable;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      semanticLabel: item.subtitle == null
          ? item.title
          : '${item.title}，${item.subtitle}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            if (isDateJump)
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(
                    alpha: isDark ? 0.22 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isCupertino
                      ? CupertinoIcons.calendar_today
                      : Icons.event_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
              )
            else
              SctvPosterImage(
                imageUrl: item.coverUrl,
                fallbackSeed: item.id,
                fallbackLabel: item.title,
                width: 84,
                height: 48,
                borderRadius: BorderRadius.circular(8),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    item.title,
                    maxLines: isDateJump ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: muted
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.onSurface,
                      height: 1.25,
                    ),
                  ),
                  if (item.subtitle != null &&
                      item.subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      item.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (item.badge != null && item.badge!.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: item.badge == '置顶' || item.badge == '已收藏'
                      ? colorScheme.primary.withValues(
                          alpha: isDark ? 0.24 : 0.12,
                        )
                      : extraColors.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.badge!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: item.badge == '置顶' || item.badge == '已收藏'
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(
              isCupertino
                  ? CupertinoIcons.chevron_right
                  : Icons.chevron_right_rounded,
              size: 16,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}
