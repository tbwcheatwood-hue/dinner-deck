import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../data/models.dart';

class AppHaptics {
  const AppHaptics._();

  static bool enabled = true;

  static void tap() {
    if (!enabled) return;
    HapticFeedback.selectionClick();
  }

  static void select() {
    if (!enabled) return;
    HapticFeedback.lightImpact();
  }

  static void success() {
    if (!enabled) return;
    HapticFeedback.mediumImpact();
  }

  static void warn() {
    if (!enabled) return;
    HapticFeedback.heavyImpact();
  }
}

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

Duration motionDuration(
  BuildContext context,
  Duration normal, {
  Duration reduced = Duration.zero,
}) => reduceMotion(context) ? reduced : normal;

class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final canAnimate = !reduceMotion(context);
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap == null
            ? null
            : () {
                AppHaptics.tap();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                AppHaptics.select();
                widget.onLongPress!();
              },
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = true),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _pressed = false),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: canAnimate && _pressed ? widget.scale : 1,
          duration: motionDuration(context, const Duration(milliseconds: 140)),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

class RecipeImage extends StatelessWidget {
  const RecipeImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.cacheWidth = 900,
    this.fallbackLabel,
  });

  final String path;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final int cacheWidth;
  final String? fallbackLabel;

  Widget _fallback(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.cobalt, AppColors.cobaltDeep, AppColors.aubergine],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -20,
            bottom: -30,
            child: Icon(
              Icons.restaurant_rounded,
              size: 150,
              color: Colors.white.withValues(alpha: 0.07),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.dinner_dining_rounded,
                  color: AppColors.cream,
                  size: 42,
                ),
                if (fallbackLabel != null) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      fallbackLabel!,
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.titleSmall?.copyWith(color: AppColors.cream),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2;
    final target = (cacheWidth * dpr / 2).round();
    Widget image;
    if (path.startsWith('assets/')) {
      image = Image.asset(
        path,
        fit: fit,
        cacheWidth: target,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, _, _) => _fallback(context),
      );
    } else if (File(path).existsSync()) {
      image = Image.file(
        File(path),
        fit: fit,
        cacheWidth: target,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, _, _) => _fallback(context),
      );
    } else {
      image = _fallback(context);
    }
    return ClipRRect(borderRadius: borderRadius, child: image);
  }
}

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    this.onTap,
    this.border = false,
    this.radius = 26,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final bool border;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? theme.cardTheme.color,
        borderRadius: BorderRadius.circular(radius),
        border: border
            ? Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.9),
              )
            : null,
        boxShadow: theme.brightness == Brightness.light
            ? [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.045),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return PressableScale(onTap: onTap, child: content);
  }
}

class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.icon,
    this.background,
    this.foreground,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final Color? background;
  final Color? foreground;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = background ?? theme.colorScheme.primaryContainer;
    final fg = foreground ?? theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 13 : 15, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: compact ? 11 : 12.5,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final String? subtitle;
  final Widget? action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.headlineSmall),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 24),
    this.maxWidth = 680,
    this.scrollable = false,
    this.controller,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double maxWidth;
  final bool scrollable;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!scrollable) return content;
    return SingleChildScrollView(
      controller: controller,
      physics: const BouncingScrollPhysics(),
      child: content,
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 56 : 76,
                height: compact ? 56 : 76,
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Icon(
                  icon,
                  size: compact ? 26 : 34,
                  color: theme.colorScheme.secondary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice({super.key, required this.message, this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: scheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 18),
              tooltip: 'Dismiss',
            ),
        ],
      ),
    );
  }
}

class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.background,
    this.foreground,
    this.size = 52,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? background;
  final Color? foreground;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final button = SizedBox(
      width: size,
      height: size,
      child: IconButton(
        onPressed: onPressed == null
            ? null
            : () {
                AppHaptics.tap();
                onPressed!();
              },
        icon: Icon(icon, size: 23),
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: background ?? theme.cardTheme.color,
          foregroundColor: foreground ?? theme.colorScheme.onSurface,
          shape: const CircleBorder(),
          side: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
    return button;
  }
}

class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed, this.color});

  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return RoundAction(
      icon: Icons.arrow_back_rounded,
      tooltip: 'Back',
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      background: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
      foreground: color,
    );
  }
}

class DifficultyMeter extends StatelessWidget {
  const DifficultyMeter({
    super.key,
    required this.difficulty,
    this.compact = false,
  });

  final String difficulty;
  final bool compact;

  int get _level => switch (difficulty) {
    'project' => 3,
    'medium' => 2,
    _ => 1,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$difficulty difficulty',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          return Container(
            width: compact ? 5 : 6,
            height: compact ? 10 : 12,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: i < _level ? scheme.secondary : scheme.outlineVariant,
              borderRadius: BorderRadius.circular(3),
            ),
          );
        }),
      ),
    );
  }
}

class MetaChip extends StatelessWidget {
  const MetaChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class ServingStepper extends StatelessWidget {
  const ServingStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 20,
    this.suffix = 'servings',
    this.compact = false,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final String suffix;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '$value $suffix',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 6,
          vertical: compact ? 2 : 4,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              enabled: value > min,
              onTap: () {
                AppHaptics.tap();
                onChanged(value - 1);
              },
              compact: compact,
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
              child: Text(
                '$value ${compact ? '' : suffix}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              enabled: value < max,
              onTap: () {
                AppHaptics.tap();
                onChanged(value + 1);
              },
              compact: compact,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? 32 : 40,
      height: compact ? 32 : 40,
      child: IconButton(
        padding: EdgeInsets.zero,
        onPressed: enabled ? onTap : null,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.surface,
          disabledForegroundColor: Theme.of(
            context,
          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

class StaggeredAppear extends StatelessWidget {
  const StaggeredAppear({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay.inMilliseconds),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final local = delay.inMilliseconds == 0
            ? value
            : ((value * (420 + delay.inMilliseconds) - delay.inMilliseconds) /
                      420)
                  .clamp(0.0, 1.0);
        return Opacity(
          opacity: local,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - local)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    builder: (context) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: builder(context),
      );
    },
  );
}

void showToast(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message), action: action));
}

class SheetTitle extends StatelessWidget {
  const SheetTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A titled card. Screens use it so sections look the same everywhere.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget? child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(title: title, subtitle: subtitle, action: action),
          if (child != null) const SizedBox(height: 12),
          ?child,
        ],
      ),
    );
  }
}

/// Per-serving nutrition and cost as small pills. Pass [servings] to show the
/// figure for a chosen serving count instead of the recipe default.
class NutritionBadges extends StatelessWidget {
  const NutritionBadges({
    super.key,
    required this.nutrition,
    this.servings,
    this.showCost = true,
    this.wrap = true,
  });

  final NutritionEstimate nutrition;
  final int? servings;
  final bool showCost;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = servings == null
        ? nutrition
        : nutrition.scaledTo(servings!.clamp(1, 40));
    final pills = <Widget>[
      AppPill(
        icon: Icons.local_fire_department_rounded,
        label: '${shown.kcalPerServing.round()} kcal',
      ),
      AppPill(
        icon: Icons.fitness_center_rounded,
        label: '${shown.proteinPerServing.round()} g protein',
      ),
      AppPill(label: '${shown.carbsPerServing.round()} g carbs'),
      AppPill(label: '${shown.fatPerServing.round()} g fat'),
      if (shown.fiberPerServing >= 1)
        AppPill(label: '${shown.fiberPerServing.round()} g fiber'),
      if (showCost && shown.costPerServing > 0)
        AppPill(label: '~\$${shown.costPerServing.toStringAsFixed(2)}'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (wrap)
          Wrap(spacing: 8, runSpacing: 8, children: pills)
        else
          Row(children: [for (final p in pills) Padding(padding: const EdgeInsets.only(right: 8), child: p)]),
        if (shown.isPartial) ...[
          const SizedBox(height: 6),
          Text(
            'Estimate: some ingredients have no nutrition data.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// Share of a recipe's ingredients already in stock.
class StockMatchBar extends StatelessWidget {
  const StockMatchBar({super.key, required this.pct, this.label = 'In stock'});

  final int pct;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = pct.clamp(0, 100);
    final color = value >= 80
        ? AppColors.green
        : value >= 40
        ? AppColors.orange
        : theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              '$value%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: value / 100,
            minHeight: 8,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

/// One to five stars. Tap a star to set it; tap the current value to clear.
class RatingStars extends StatelessWidget {
  const RatingStars({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 24,
    this.allowClear = true,
  });

  final int? value;
  final ValueChanged<int?> onChanged;
  final double size;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stars = List.generate(5, (index) {
      final filled = (value ?? 0) > index;
      return Semantics(
        button: true,
        label: '${index + 1} star${index == 0 ? '' : 's'}',
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: size + 12, height: size + 12),
          tooltip: '${index + 1} star${index == 0 ? '' : 's'}',
          onPressed: () {
            AppHaptics.tap();
            final next = index + 1;
            onChanged(allowClear && value == next ? null : next);
          },
          icon: Icon(
            filled ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: filled ? AppColors.orange : scheme.onSurfaceVariant,
          ),
        ),
      );
    });
    return Row(mainAxisSize: MainAxisSize.min, children: stars);
  }
}

/// Switch between metric and US amounts.
class SegmentedUnitToggle extends StatelessWidget {
  const SegmentedUnitToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final UnitSystem value;
  final ValueChanged<UnitSystem> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<UnitSystem>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: UnitSystem.metric, label: Text('Metric')),
        ButtonSegment(value: UnitSystem.us, label: Text('US')),
      ],
      selected: {value},
      onSelectionChanged: (selection) {
        if (selection.isEmpty) return;
        onChanged(selection.first);
      },
    );
  }
}
