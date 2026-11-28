import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/subscription_info.dart';
import '../services/auth_service.dart';
import '../services/billing_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/ds_components.dart';
import '../widgets/premium_ui.dart';

/// Plano e cobrança — visão do admin do tenant (não superadmin hub).
class BillingPlanScreen extends StatefulWidget {
  const BillingPlanScreen({super.key});

  @override
  State<BillingPlanScreen> createState() => _BillingPlanScreenState();
}

class _BillingPlanScreenState extends State<BillingPlanScreen> {
  SubscriptionInfo? _subscription;
  List<MetaRateCard> _metaRates = const [];
  List<FiscalDocument> _fiscalDocs = const [];
  bool _loading = true;
  String? _error;
  String? _loadingPlan;
  bool _openingPortal = false;

  List<_PlanOption> _plans = const <_PlanOption>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final tenantId = authService.tenantId ?? '';
    try {
      final sub = tenantId.isEmpty
          ? null
          : await subscriptionService.fetchSubscription(tenantId);

      List<MetaRateCard> rates = const [];
      try {
        rates = await billingService.fetchMetaRates();
      } catch (_) {
        rates = const [];
      }

      List<FiscalDocument> docs = const [];
      try {
        docs = await billingService.fetchFiscalDocuments();
      } catch (_) {
        docs = const [];
      }

      List<_PlanOption> plans = const [];
      try {
        final money = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
        final count = NumberFormat.decimalPattern('pt_BR');
        plans = (await billingService.fetchV2Plans()).map((p) {
          final units = (p['operational_units'] as num?)?.toInt() ?? 0;
          final price = double.tryParse('${p['price']}') ?? 0;
          final label = p['label'].toString();
          return _PlanOption(
            id: p['code'].toString(),
            name: label,
            priceLabel: '${money.format(price)}/mês',
            price: price,
            units: units,
            unitsLabel: '${count.format(units)} mensagens/mês',
            benefits: _benefitsFor(label, units),
            key: _catalogKeyFor(label),
          );
        }).toList();
      } catch (_) {
        plans = const [];
      }

      if (!mounted) return;
      setState(() {
        _subscription = sub;
        _metaRates = rates;
        _fiscalDocs = docs;
        _plans = plans;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível carregar o plano.';
      });
    }
  }

  Future<void> _changePlan(String plan) async {
    setState(() => _loadingPlan = plan);
    try {
      final session = await billingService.createCheckoutSession(plan);
      final ok = await launchUrl(
        Uri.parse(session.checkoutUrl),
        mode: LaunchMode.platformDefault,
      );
      if (!ok && mounted) {
        _snack('Não foi possível abrir o checkout.', error: true);
      }
      await _load();
    } catch (e) {
      if (mounted) {
        _snack(
          'Checkout indisponível no momento. Contate o suporte Atende Ai se precisar alterar o plano.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPlan = null);
    }
  }

  Future<void> _openPortal() async {
    setState(() => _openingPortal = true);
    try {
      final session = await billingService.createPortalSession();
      final ok = await launchUrl(
        Uri.parse(session.portalUrl),
        mode: LaunchMode.platformDefault,
      );
      if (!ok && mounted) {
        _snack('Não foi possível abrir o portal.', error: true);
      }
    } catch (_) {
      if (mounted) {
        _snack(
          'Portal de pagamento ainda não configurado para esta conta.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _openingPortal = false);
    }
  }

  void _snack(String message, {bool error = false}) {
    showAppToast(
      context,
      message: message,
      tone: error ? AppToastTone.error : AppToastTone.success,
    );
  }

  String _planLabel(String plan) {
    switch (plan.toLowerCase()) {
      case 'starter':
      case 'inicial':
        return 'Inicial';
      case 'essencial':
        return 'Essencial';
      case 'growth':
      case 'crescimento':
        return 'Crescimento';
      case 'pro':
      case 'professional':
      case 'profissional':
        return 'Profissional';
      case 'enterprise':
      case 'empresarial':
        return 'Empresarial';
      case 'on_demand':
      case 'ondemand':
      case 'payg':
        return 'Sob demanda';
      default:
        final match = _plans.where((p) => p.key == plan.toLowerCase()).firstOrNull;
        return match?.name ?? plan;
    }
  }

  String _statusLabel(String status) {
    switch (status.trim().toLowerCase()) {
      case 'active':
        return 'Ativo';
      case 'trialing':
        return 'Em teste';
      case 'past_due':
        return 'Pagamento pendente';
      case 'canceled':
      case 'cancelled':
        return 'Cancelado';
      case 'inactive':
        return 'Inativo';
      default:
        return status.isEmpty ? '—' : status;
    }
  }

  static String _catalogKeyFor(String label) {
    final n = label.trim().toLowerCase();
    if (n.contains('profissional') || n == 'pro') return 'professional';
    if (n.contains('crescimento') || n == 'growth') return 'growth';
    if (n.contains('essencial')) return 'essencial';
    if (n.contains('inicial') || n == 'starter') return 'starter';
    if (n.contains('empresarial') || n == 'enterprise') return 'enterprise';
    return n;
  }

  static List<String> _benefitsFor(String label, int units) {
    final base = <String>[
      'Até ${NumberFormat.decimalPattern('pt_BR').format(units)} mensagens de atendimento/mês',
      'Painel web e automações WhatsApp',
      'Suporte pelo canal do plano',
    ];
    final n = label.toLowerCase();
    if (n.contains('profissional') || n.contains('crescimento') || n.contains('empresarial')) {
      base.add('Prioridade em atualizações e onboarding');
    }
    if (n.contains('empresarial')) {
      base.add('Acompanhamento consultivo dedicado');
    }
    return base;
  }

  bool _isCurrentPlan(_PlanOption plan, String current) {
    final c = current.toLowerCase();
    return c == plan.key ||
        _planLabel(c).toLowerCase() == plan.name.toLowerCase() ||
        (c.contains('pro') && plan.key == 'professional');
  }

  String _formatMoney(MetaRateCard rate) {
    final fmt = NumberFormat.currency(
      locale: 'pt_BR',
      symbol: rate.currency == 'BRL' ? r'R$' : '${rate.currency} ',
    );
    return fmt.format(rate.rate);
  }

  @override
  Widget build(BuildContext context) {
    return PremiumPageBackground(
      intensity: AmbientIntensity.soft,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: AppColors.text)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                )
              : _buildContent()),
    );
  }

  Widget _buildContent() {
    final sub = _subscription;
    final current = sub?.plan ?? 'starter';
    final used = sub?.usedMessages ?? 0;
    final limit = sub?.monthlyMessageLimit ?? 0;
    final remaining = sub?.remainingMessages ?? 0;
    final countFmt = NumberFormat.decimalPattern('pt_BR');
    final catalogMatch = _plans.where((p) => _isCurrentPlan(p, current)).toList();
    final catalogUnits = catalogMatch.isEmpty ? 0 : catalogMatch.first.units;
    final diverge = limit > 0 && catalogUnits > 0 && limit != catalogUnits;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionCard(
                title: 'Plano atual',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _planLabel(current),
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.successSurface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            _statusLabel(sub?.status ?? ''),
                            style: const TextStyle(
                              color: AppColors.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (sub?.renewalDate != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Próxima renovação: ${DateFormat('dd/MM/yyyy').format(sub!.renewalDate!)}',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      'Consumo do período',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (limit > 0) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (used / limit).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceAlt,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${countFmt.format(used)} / ${countFmt.format(limit)} mensagens · ${countFmt.format(remaining)} restantes',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 12),
                      ),
                    ] else
                      Text(
                        used > 0
                            ? '${countFmt.format(used)} mensagens registradas neste período'
                            : 'Sem limite mensal informado para este plano.',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 12),
                      ),
                    if (diverge) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warningSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          'Limite da assinatura: ${countFmt.format(limit)} msgs/mês. '
                          'Catálogo do plano ${_planLabel(current)} lista ${countFmt.format(catalogUnits)}. '
                          'O consumo segue o limite da assinatura; alinhamento comercial sob análise.',
                          style: const TextStyle(color: AppColors.warning, fontSize: 12, height: 1.35),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Planos disponíveis',
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (_plans.isEmpty)
                const Text(
                  'Planos indisponíveis no momento. Fale com o suporte Atende Ai.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                )
              else
                LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= 720;
                    final currentOpt = _plans.cast<_PlanOption?>().firstWhere(
                          (p) => p != null && _isCurrentPlan(p, current),
                          orElse: () => null,
                        );
                    final currentUnits = currentOpt?.units ?? limit;
                    final currentPrice = currentOpt?.price ?? 0;
                    final children = [
                      for (final plan in _plans)
                        _PlanCard(
                          option: plan,
                          selected: _isCurrentPlan(plan, current),
                          loading: _loadingPlan == plan.id,
                          actionLabel: () {
                            if (_isCurrentPlan(plan, current)) return 'Plano atual';
                            final byUnits = plan.units != currentUnits;
                            if (byUnits && plan.units > currentUnits) {
                              return 'Fazer upgrade';
                            }
                            if (byUnits && plan.units < currentUnits) {
                              return 'Fazer downgrade';
                            }
                            if (plan.price > currentPrice) return 'Fazer upgrade';
                            if (plan.price < currentPrice) return 'Fazer downgrade';
                            return 'Alterar plano';
                          }(),
                          onUpgrade: () => _changePlan(plan.id),
                        ),
                    ];
                    if (!wide) {
                      return Column(
                        children: [
                          for (var i = 0; i < children.length; i++) ...[
                            children[i],
                            if (i < children.length - 1) const SizedBox(height: 10),
                          ],
                        ],
                      );
                    }
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final child in children)
                          SizedBox(width: (c.maxWidth - 12) / 2, child: child),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Portal de pagamento',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gerencie cartão, faturas Stripe e dados de cobrança no portal seguro.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _openingPortal ? null : _openPortal,
                      icon: _openingPortal
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(
                        _openingPortal ? 'Abrindo…' : 'Abrir portal',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Custos Meta (WhatsApp)',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cobrança da Meta é separada da assinatura Atende Ai. '
                      'Valores abaixo são estimativas por categoria (Brasil), quando disponíveis na API.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_metaRates.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Text(
                          'Estimativas Meta ainda não disponíveis. Consulte a documentação oficial da Meta para tarifas atuais.',
                          style: TextStyle(
                            color: AppColors.textSoft,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      )
                    else
                      ..._metaRates.map(
                        (rate) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  rate.category,
                                  style: const TextStyle(
                                    color: AppColors.text,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                _formatMoney(rate),
                                style: const TextStyle(
                                  color: AppColors.primarySoft,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Notas fiscais',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_fiscalDocs.isEmpty ||
                        _fiscalDocs.every((d) => !d.isConfigured))
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Emissão de NF ainda não configurada',
                              style: TextStyle(
                                color: AppColors.text,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Quando a integração fiscal estiver ativa, as notas aparecerão aqui.',
                              style: TextStyle(
                                color: AppColors.textSoft,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ..._fiscalDocs.map(
                        (doc) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            doc.competence,
                            style: const TextStyle(color: AppColors.text),
                          ),
                          subtitle: Text(
                            _statusLabel(doc.status),
                            style: const TextStyle(color: AppColors.textMuted),
                          ),
                          trailing: doc.downloadUrl == null
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.download_rounded),
                                  onPressed: () => launchUrl(
                                    Uri.parse(doc.downloadUrl!),
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanOption {
  const _PlanOption({
    required this.id,
    required this.name,
    required this.priceLabel,
    required this.price,
    required this.units,
    required this.unitsLabel,
    required this.benefits,
    this.key = '',
  });

  final String id;
  final String name;
  final String priceLabel;
  final double price;
  final int units;
  final String unitsLabel;
  final List<String> benefits;
  final String key;
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.option,
    required this.selected,
    required this.loading,
    required this.actionLabel,
    required this.onUpgrade,
  });

  final _PlanOption option;
  final bool selected;
  final bool loading;
  final String actionLabel;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: selected ? AppColors.primaryMuted : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  option.name,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (selected)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.successSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Atual',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            option.priceLabel,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            option.unitsLabel,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          for (final b in option.benefits)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_rounded, size: 14, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      b,
                      style: const TextStyle(
                        color: AppColors.textSoft,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: selected
                ? OutlinedButton(
                    onPressed: null,
                    child: Text(actionLabel),
                  )
                : actionLabel.toLowerCase().contains('downgrade')
                    ? OutlinedButton(
                        onPressed: loading ? null : onUpgrade,
                        child: loading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(actionLabel),
                      )
                    : FilledButton(
                        onPressed: loading ? null : onUpgrade,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                        ),
                        child: loading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(actionLabel),
                      ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
