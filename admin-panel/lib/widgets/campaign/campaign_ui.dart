import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/campaign.dart';
import '../../theme/app_tokens.dart';
import '../../utils/campaign_format.dart';
import '../ui_kit.dart';

class CampaignStatusBadge extends StatelessWidget {
  const CampaignStatusBadge({super.key, required this.status, this.compact = false});

  final String status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.pill,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        campaignStatusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  static Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'draft':
        return AppColors.textMuted;
      case 'validated':
        return AppColors.info;
      case 'running':
        return AppColors.primary;
      case 'paused':
        return AppColors.warning;
      case 'completed':
        return AppColors.success;
      case 'cancelled':
      case 'canceled':
        return AppColors.textSoft;
      default:
        if (status.contains('fail')) return AppColors.danger;
        return AppColors.textMuted;
    }
  }
}

class CampaignMetricsStrip extends StatelessWidget {
  const CampaignMetricsStrip({
    super.key,
    required this.loading,
    required this.campaignCount,
    this.sentTotal,
    this.deliveredTotal,
    this.deliveryRate,
    this.metaEstimateLabel,
  });

  final bool loading;
  final int campaignCount;
  final int? sentTotal;
  final int? deliveredTotal;
  final double? deliveryRate;
  final String? metaEstimateLabel;

  String _fmtInt(int? v) => v == null ? '—' : '$v';

  String _fmtRate(double? v) => formatCampaignPercent(v);

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      _metric(
        label: 'Campanhas',
        value: '$campaignCount',
        helper: 'Cadastradas no tenant',
        icon: Icons.campaign_outlined,
        accent: AppColors.primary,
      ),
      _metric(
        label: 'Mensagens enviadas',
        value: _fmtInt(sentTotal),
        helper: 'Enviadas ou posterior',
        icon: Icons.send_outlined,
        accent: AppColors.accentBlue,
      ),
      _metric(
        label: 'Mensagens entregues',
        value: _fmtInt(deliveredTotal),
        helper: 'Entregues ou lidas',
        icon: Icons.done_all_outlined,
        accent: AppColors.success,
      ),
      _metric(
        label: 'Taxa de entrega',
        value: _fmtRate(deliveryRate),
        helper: 'Entregues ÷ resultado conhecido',
        icon: Icons.insights_outlined,
        accent: AppColors.accentSecondary,
      ),
    ];
    if (loading) {
      return LayoutBuilder(
        builder: (ctx, c) => _metricRow(c.maxWidth, List.generate(4, (_) => const _SkeletonMetric())),
      );
    }
    return LayoutBuilder(
      builder: (ctx, c) => _metricRow(
        c.maxWidth,
        cards,
      ),
    );
  }

  Widget _metric({
    required String label,
    required String value,
    required String helper,
    required IconData icon,
    required Color accent,
  }) {
    return AppMetricCard(
      label: label,
      value: value,
      helper: helper,
      icon: icon,
      accent: accent,
      fullWidth: true,
    );
  }

  int _columnsFor(double w) {
    if (w < 420) return 1;
    if (w < 640) return 2;
    if (w < 900) return 3;
    return 4;
  }

  Widget _metricRow(double maxWidth, List<Widget> children) {
    final cols = _columnsFor(maxWidth);
    // Altura mínima segura p/ ícone + rótulo + valor + helper (evita overflow).
    const cardH = 152.0;
    final gap = AppSpacing.sm;
    final cellW = (maxWidth - gap * (cols - 1)) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: children
          .map(
            (w) => SizedBox(
              width: cellW.clamp(140, maxWidth),
              height: cardH,
              child: w,
            ),
          )
          .toList(),
    );
  }
}

class _SkeletonMetric extends StatelessWidget {
  const _SkeletonMetric();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 136,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.lg,
        border: Border.all(color: AppColors.border),
      ),
      child: const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class CampaignProgressBar extends StatelessWidget {
  const CampaignProgressBar({super.key, required this.item});

  final CampaignSummaryModel item;

  @override
  Widget build(BuildContext context) {
    final total = item.totalRecipients;
    if (total <= 0) {
      return const Text('Sem destinatários', style: TextStyle(color: AppColors.textSoft, fontSize: 12));
    }
    final progress = item.processingProgress.clamp(0.0, 1.0);
    final pct = formatCampaignPercent(progress * 100);

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: AppRadius.pill,
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.surfaceSoft,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 52,
          child: Text(
            pct,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class CampaignSendBlockBanner extends StatelessWidget {
  const CampaignSendBlockBanner({
    super.key,
    required this.title,
    required this.message,
    this.onOpenPlan,
  });

  final String title;
  final String message;
  final VoidCallback? onOpenPlan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: AppRadius.lg,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline, color: AppColors.warning, size: 22),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(message, style: const TextStyle(color: AppColors.textMuted, fontSize: 12, height: 1.45)),
                if (onOpenPlan != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextButton.icon(
                    onPressed: onOpenPlan,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Ver meu plano'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}