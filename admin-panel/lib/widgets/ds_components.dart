import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.secondary,
    this.busy = false,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool busy;
  final bool expanded;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final Color bg;
    final Color fg;
    final Color border;
    List<BoxShadow> shadows = const [];

    switch (widget.variant) {
      case AppButtonVariant.primary:
        bg = enabled
            ? (_hovered ? AppColors.primaryHover : AppColors.primary)
            : AppColors.primary.withValues(alpha: 0.35);
        fg = AppColors.onPrimary;
        border = bg;
        if (enabled) shadows = AppShadows.primaryCta;
      case AppButtonVariant.secondary:
        bg = enabled
            ? (_hovered ? AppColors.surfaceHover : AppColors.surfaceElevated)
            : AppColors.surfaceElevated.withValues(alpha: 0.5);
        fg = AppColors.text;
        border = _hovered ? AppColors.borderInteractive : AppColors.border;
      case AppButtonVariant.ghost:
        bg = _hovered && enabled ? AppColors.navHover : Colors.transparent;
        fg = AppColors.textMuted;
        border = Colors.transparent;
      case AppButtonVariant.danger:
        bg = enabled
            ? (_hovered
                ? AppColors.danger.withValues(alpha: 0.22)
                : AppColors.errorSurface)
            : AppColors.errorSurface.withValues(alpha: 0.5);
        fg = AppColors.danger;
        border = AppColors.danger.withValues(alpha: 0.45);
    }

    final child = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: fg,
            ),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 18, color: fg),
        if ((widget.icon != null || widget.busy) && widget.label.isNotEmpty)
          const SizedBox(width: 8),
        if (widget.label.isNotEmpty)
          Text(
            widget.label,
            style: GoogleFonts.inter(
              color: fg,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: AppMotion.hoverOf(context),
        transform: Matrix4.translationValues(0, enabled && _hovered ? -1 : 0, 0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: AnimatedContainer(
              duration: AppMotion.hoverOf(context),
              constraints: BoxConstraints(
                minHeight: AppLayout.actionMinHeight,
                minWidth: widget.expanded ? double.infinity : 48,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(AppRadius.button),
                border: Border.all(color: border),
                boxShadow: shadows,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

enum AppToastTone { success, error, warning, info }

void showAppToast(
  BuildContext context, {
  required String message,
  AppToastTone tone = AppToastTone.info,
  Duration duration = const Duration(seconds: 4),
}) {
  final Color bg;
  final Color fg;
  final IconData icon;
  switch (tone) {
    case AppToastTone.success:
      bg = AppColors.successSurface;
      fg = AppColors.success;
      icon = Icons.check_circle_outline_rounded;
    case AppToastTone.error:
      bg = AppColors.errorSurface;
      fg = AppColors.danger;
      icon = Icons.error_outline_rounded;
    case AppToastTone.warning:
      bg = AppColors.warningSurface;
      fg = AppColors.warning;
      icon = Icons.warning_amber_rounded;
    case AppToastTone.info:
      bg = AppColors.infoSurface;
      fg = AppColors.info;
      icon = Icons.info_outline_rounded;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: duration,
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.md,
        side: BorderSide(color: fg.withValues(alpha: 0.35)),
      ),
      content: Row(
        children: [
          Icon(icon, color: fg, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                color: AppColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    this.description,
    this.actions,
  });

  final String title;
  final String? description;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackActions =
              actions != null && actions!.isNotEmpty && constraints.maxWidth < 720;
          final titleBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: compact ? 25 : 30,
                  fontWeight: FontWeight.w700,
                  height: compact ? 30 / 25 : 36 / 30,
                  letterSpacing: -1.2,
                ),
              ),
              if (description != null && description!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  description!,
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 14,
                    height: 21 / 14,
                  ),
                ),
              ],
            ],
          );

          if (stackActions) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: actions!),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: titleBlock),
              if (actions != null && actions!.isNotEmpty) ...[
                const SizedBox(width: 16),
                Wrap(spacing: 8, runSpacing: 8, children: actions!),
              ],
            ],
          );
        },
      ),
    );
  }
}

class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.message,
    this.tone = AppToastTone.info,
    this.icon,
  });

  final String message;
  final AppToastTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = AppStatusColors.surface(tone.name == 'error' ? 'error' : tone.name);
    final fg = AppStatusColors.foreground(tone.name == 'error' ? 'error' : tone.name);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.md,
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? Icons.info_outline_rounded, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                color: AppColors.text,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
