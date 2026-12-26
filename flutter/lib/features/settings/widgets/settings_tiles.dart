import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

/// Platform-adapted grouped section container for `SettingsScreen`.
class SettingsSectionGroup extends StatelessWidget {
  /// Creates a [SettingsSectionGroup].
  const SettingsSectionGroup({
    super.key,
    required this.title,
    required this.isCupertino,
    required this.children,
  });

  /// Section title displayed above the grouped card.
  final String title;

  /// Whether Cupertino inset-grouped styling should be applied.
  final bool isCupertino;

  /// Ordered setting tile rows separated by hairline dividers.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extraColors = SctvExtraColors.of(context);
    final radius = BorderRadius.circular(
      isCupertino ? SctvMotion.radiusMd : SctvMotion.radiusLg,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(left: isCupertino ? 12 : 4, bottom: 10),
          child: isCupertino
              ? Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : SctvSectionHeader(title: title),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: radius,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Column(
              children: <Widget>[
                for (var i = 0; i < children.length; i++) ...<Widget>[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.75,
                      indent: 16,
                      endIndent: isCupertino ? 0 : 16,
                      color: extraColors.dividerHairline,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Settings tile embedding an [AdaptiveSegmentedControl] beneath [title].
class SettingsSegmentedTile<T extends Object> extends StatelessWidget {
  /// Creates a [SettingsSegmentedTile].
  const SettingsSegmentedTile({
    super.key,
    required this.title,
    required this.value,
    required this.segments,
    required this.onChanged,
  });

  /// Setting label displayed above the segmented selector.
  final String title;

  /// Currently selected segment value.
  final T value;

  /// Ordered map of selectable values to localized labels.
  final Map<T, String> segments;

  /// Invoked when the user chooses a new value.
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          AdaptiveSegmentedControl<T>(
            selected: value,
            segments: segments,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// Settings tile rendering one-tap default playback speed pills from
/// canonical [sctvPlaybackSpeeds] formatted via [formatPlaybackSpeed].
class SettingsSpeedPillsTile extends StatelessWidget {
  /// Creates a [SettingsSpeedPillsTile].
  const SettingsSpeedPillsTile({
    super.key,
    required this.title,
    required this.selectedSpeed,
    required this.onSelected,
  });

  /// Setting heading (`默认倍速`).
  final String title;

  /// Currently persisted default playback speed.
  final double selectedSpeed;

  /// Invoked when the user selects a new speed multiplier.
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              for (var i = 0; i < sctvPlaybackSpeeds.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _SpeedPillButton(
                    label: formatPlaybackSpeed(sctvPlaybackSpeeds[i]),
                    selected:
                        (sctvPlaybackSpeeds[i] - selectedSpeed).abs() < 0.01,
                    onTap: () => onSelected(sctvPlaybackSpeeds[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeedPillButton extends StatelessWidget {
  const _SpeedPillButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SctvMotion.radiusSm),
      color: selected ? colorScheme.secondaryContainer : Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SctvMotion.radiusSm),
          border: Border.all(
            color: selected ? Colors.transparent : colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurface,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings toggle row pairing title + subtitle with `Switch.adaptive`.
class SettingsSwitchTile extends StatelessWidget {
  /// Creates a [SettingsSwitchTile].
  const SettingsSwitchTile({
    super.key,
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  /// Stable key assigned to the inner `Switch.adaptive`.
  final Key switchKey;

  /// Primary setting label.
  final String title;

  /// Explanatory caption beneath [title].
  final String subtitle;

  /// Current boolean value.
  final bool value;

  /// Called when the switch is toggled.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(key: switchKey, value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// Read-only informational settings row (for example, download storage path).
class SettingsInfoTile extends StatelessWidget {
  /// Creates a [SettingsInfoTile].
  const SettingsInfoTile({
    super.key,
    required this.title,
    required this.value,
    required this.isCupertino,
  });

  /// Row title.
  final String title;

  /// Informational value displayed beneath [title].
  final String value;

  /// Controls platform-native folder icon.
  final bool isCupertino;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(
            isCupertino ? CupertinoIcons.folder : Icons.folder_outlined,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// Tappable action tile with adaptive inline progress spinner while busy.
class SettingsActionTile extends StatelessWidget {
  /// Creates a [SettingsActionTile].
  const SettingsActionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isBusy,
    required this.onTap,
  });

  /// Primary action caption.
  final String title;

  /// Clarifying detail displayed beneath [title].
  final String subtitle;

  /// Whether the action is currently executing.
  final bool isBusy;

  /// Tap callback; disabled while [isBusy] is `true`.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      onTap: isBusy ? null : onTap,
      borderRadius: BorderRadius.zero,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (isBusy) ...<Widget>[
            const SizedBox(width: 12),
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator.adaptive(strokeWidth: 2),
            ),
          ],
        ],
      ),
    );
  }
}
