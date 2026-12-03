import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Common frame for every wizard page: progress, title, content, buttons.
/// The content column is capped in width and centred, so the same layout
/// serves the square 3.92" panel and a widescreen QEMU window alike.
class StepScaffold extends StatelessWidget {
  const StepScaffold({
    super.key,
    required this.title,
    required this.child,
    required this.stepIndex,
    required this.stepCount,
    this.subtitle,
    this.onBack,
    this.onNext,
    this.nextLabel = 'Next',
    this.busy = false,
    this.error,
    this.secondary,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final int stepIndex;
  final int stepCount;
  final VoidCallback? onBack;

  /// Null disables the primary button.
  final VoidCallback? onNext;
  final String nextLabel;
  final bool busy;
  final String? error;

  /// Optional extra action next to the primary button (e.g. "Skip").
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProgressDots(index: stepIndex, count: stepCount),
                const SizedBox(height: 20),
                Text(title, style: theme.textTheme.headlineLarge),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 16),
                Expanded(child: child),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    error!,
                    key: const Key('step-error'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onBack != null)
                      TextButton(
                        key: const Key('back-button'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.onSurface,
                        ),
                        onPressed: busy ? null : onBack,
                        child: const Text('Back'),
                      ),
                    const Spacer(),
                    if (secondary != null) ...[
                      secondary!,
                      const SizedBox(width: 12),
                    ],
                    FilledButton(
                      key: const Key('next-button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.onSurface,
                        foregroundColor: AppColors.background,
                        disabledBackgroundColor:
                            AppColors.backgroundVariant,
                        disabledForegroundColor:
                            AppColors.onSurfaceVariantDark,
                        minimumSize: const Size(120, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      onPressed: busy ? null : onNext,
                      child: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(nextLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          Container(
            width: i == index ? 22 : 8,
            height: 8,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(
              color: i <= index
                  ? AppColors.onSurface
                  : AppColors.onSurfaceVariantDark,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}
