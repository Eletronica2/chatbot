import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/conversation.dart';
import '../models/dashboard_overview.dart';
import '../models/subscription_info.dart';
import '../models/whatsapp_account.dart';
import '../services/auth_service.dart';
import '../services/conversation_service.dart';
import '../services/dashboard_service.dart';
import '../services/lead_service.dart';
import '../services/subscription_service.dart';
import '../services/whatsapp_account_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';
import '../widgets/atenda_logo.dart';
import '../widgets/operation_hub_panel.dart';
import '../widgets/premium_ui.dart';
import '../widgets/ui_kit.dart';

const Set<String> _pendingLeadStatuses = {'new', 'contacted', 'qualified'};

class OverviewScreen extends StatefulWidget {
  const OverviewScreen({
    super.key,
    required this.onOpenConversations,
    required this.onOpenAutomations,
    this.onOpenWhatsApp,
    this.onOpenBilling,
    this.onOpenClients,
    this.onOpenLeads,
    this.onOpenTeam,
  });

  final VoidCallback onOpenConversations;
  final VoidCallback onOpenAutomations;
  final VoidCallback? onOpenWhatsApp;
  final VoidCallback? onOpenBilling;
  final VoidCallback? onOpenClients;
  final VoidCallback? onOpenLeads;
  final VoidCallback? onOpenTeam;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late Future<_OverviewData> _future;

  String get _tenantId => authService.tenantId ?? 'default';

  bool get _isSystemHomeContext =>
      authService.isSuperadmin &&
      _tenantId == (authService.homeTenantId ?? '');

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_OverviewData> _load() async {
    if (_isSystemHomeContext) {
      final results = await Future.wait<dynamic>([
        dashboardService.fetchOverview(),
        leadService.summary().then<LeadSummary?>((v) => v).catchError((_) => null),
        leadService
            .listLeads(limit: 50)
            .then<List<Lead>?>((v) => v)
            .catchError((_) => null),
      ]);
      final leads = results[2] as List<Lead>?;
      return _OverviewData.saas(
        overview: results[0] as DashboardOverviewModel,
        leadSummary: results[1] as LeadSummary?,
        pendingLeads: leads
            ?.where((l) => _pendingLeadStatuses.contains(l.status))
            .take(5)
            .toList(),
      );
    }

    final results = await Future.wait<dynamic>([
      dashboardService.fetchOverview(),
      conversationService.fetchConversations(),
      subscriptionService.fetchSubscription(_tenantId),
      whatsAppAccountService.listAccounts(_tenantId),
    ]);

    return _OverviewData.tenant(
      overview: results[0] as DashboardOverviewModel,
      conversations: results[1] as List<Conversation>,
      subscription: results[2] as SubscriptionInfo,
      whatsappAccounts: results[3] as List<WhatsAppAccountModel>,
    );
  }

  void _refresh() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return PremiumPageBackground(
      intensity: AmbientIntensity.soft,
      child: FutureBuilder<_OverviewData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _OverviewSkeleton();
          }
          if (snapshot.hasError) {
            return AppEmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Não foi possível carregar a visão geral',
              message:
                  'A consulta falhou. Verifique a conexão e tente de novo.',
              action: FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar novamente'),
              ),
            );
          }

          final data = snapshot.data;
          if (data == null) {
            return AppEmptyState(
              icon: Icons.dashboard_outlined,
              title: 'Sem dados',
              message: 'Nenhum dado retornado para este contexto.',
              action: FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Atualizar'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            color: AppColors.primary,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppPageInsets.of(context),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: _FadeIn(
                      child: data.isSaasHome
                          ? _SaasOverview(
                              data: data,
                              maxWidth: constraints.maxWidth,
                              onOpenClients: widget.onOpenClients,
                              onOpenBilling: widget.onOpenBilling,
                              onOpenLeads: widget.onOpenLeads,
                              onRefresh: _refresh,
                            )
                          : _TenantOverview(
                              data: data,
                              maxWidth: constraints.maxWidth,
                              onOpenConversations: widget.onOpenConversations,
                              onOpenAutomations: widget.onOpenAutomations,
                              onOpenWhatsApp: widget.onOpenWhatsApp,
                              onOpenTeam: widget.onOpenTeam,
                            ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _OverviewData {
  const _OverviewData._({
    required this.overview,
    required this.conversations,
    required this.whatsappAccounts,
    required this.isSaasHome,
    this.subscription,
    this.leadSummary,
    this.pendingLeads,
  });

  factory _OverviewData.saas({
    required DashboardOverviewModel overview,
    LeadSummary? leadSummary,
    List<Lead>? pendingLeads,
  }) {
    return _OverviewData._(
      overview: overview,
      conversations: const [],
      whatsappAccounts: const [],
      isSaasHome: true,
      leadSummary: leadSummary,
      pendingLeads: pendingLeads,
    );
  }

  factory _OverviewData.tenant({
    required DashboardOverviewModel overview,
    required List<Conversation> conversations,
    required SubscriptionInfo subscription,
    required List<WhatsAppAccountModel> whatsappAccounts,
  }) {
    return _OverviewData._(
      overview: overview,
      conversations: conversations,
      subscription: subscription,
      whatsappAccounts: whatsappAccounts,
      isSaasHome: false,
    );
  }

  final DashboardOverviewModel overview;
  final List<Conversation> conversations;
  final SubscriptionInfo? subscription;
  final List<WhatsAppAccountModel> whatsappAccounts;
  final bool isSaasHome;
  final LeadSummary? leadSummary;
  final List<Lead>? pendingLeads;

  int leadCount(String status) => leadSummary?.byStatus[status] ?? 0;

  int? get pendingLeadCount {
    if (leadSummary == null) return null;
    return _pendingLeadStatuses.fold<int>(0, (sum, s) => sum + leadCount(s));
  }

  int get waitingConversations =>
      conversations.where((c) => c.unreadCount > 0).length;

  DashboardKpiModel? kpiContaining(String needle) {
    final n = needle.toLowerCase();
    for (final item in overview.kpis) {
      if (item.label.toLowerCase().contains(n)) return item;
    }
    return null;
  }

  WhatsAppAccountModel? get defaultWhatsApp {
    for (final item in whatsappAccounts) {
      if (item.isDefault) return item;
    }
    return whatsappAccounts.isNotEmpty ? whatsappAccounts.first : null;
  }
}

class _SaasOverview extends StatelessWidget {
  const _SaasOverview({
    required this.data,
    required this.maxWidth,
    this.onOpenClients,
    this.onOpenBilling,
    this.onOpenLeads,
    this.onRefresh,
  });

  final _OverviewData data;
  final double maxWidth;
  final VoidCallback? onOpenClients;
  final VoidCallback? onOpenBilling;
  final VoidCallback? onOpenLeads;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final tenants = data.kpiContaining('tenant');
    final pastDue = data.kpiContaining('atraso');
    final mrr = data.kpiContaining('mrr');
    final messages = data.kpiContaining('mensag');
    final twoCol = maxWidth >= 900;
    final pastDueZero = _isZero(pastDue?.value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SaasHeader(
          compact: maxWidth < 720,
          onOpenLeads: onOpenLeads,
          onOpenClients: onOpenClients,
          onRefresh: onRefresh,
        ),
        const SizedBox(height: 20),
        _LeadsPanel(
          data: data,
          wide: maxWidth >= 980,
          onOpenLeads: onOpenLeads,
        ),
        const SizedBox(height: 16),
        _KpiGrid(
          maxWidth: maxWidth,
          items: [
            _KpiSpec(
              label: 'Empresas ativas',
              value: tenants?.value ?? '—',
              hint: tenants?.helper,
              accent: AppColors.primary,
              icon: Icons.apartment_rounded,
              onTap: onOpenClients,
            ),
            _KpiSpec(
              label: 'MRR estimado',
              value: mrr?.value ?? '—',
              hint: mrr?.helper,
              accent: AppColors.success,
              icon: Icons.trending_up_rounded,
              onTap: onOpenBilling,
            ),
            _KpiSpec(
              label: 'Planos em atraso',
              value: pastDue?.value ?? '—',
              hint: pastDue?.helper ?? (pastDueZero ? 'Tudo em dia' : null),
              accent: pastDueZero ? AppColors.textMuted : AppColors.danger,
              icon: pastDueZero
                  ? Icons.verified_outlined
                  : Icons.error_outline_rounded,
              onTap: onOpenBilling ?? onOpenClients,
            ),
            _KpiSpec(
              label: 'Mensagens no mês',
              value: messages?.value ?? '—',
              hint: messages?.helper,
              accent: AppColors.accentBlue,
              icon: Icons.chat_bubble_outline_rounded,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (twoCol)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _TopTenantsCard(
                    items: data.overview.topTenants,
                    onOpenClients: onOpenClients,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child:
                      _RecentActivityCard(events: data.overview.recentEvents),
                ),
              ],
            ),
          )
        else ...[
          _TopTenantsCard(
            items: data.overview.topTenants,
            onOpenClients: onOpenClients,
          ),
          const SizedBox(height: 12),
          _RecentActivityCard(events: data.overview.recentEvents),
        ],
      ],
    );
  }

  static bool _isZero(String? value) {
    final n = int.tryParse((value ?? '').replaceAll(RegExp(r'[^\d]'), ''));
    return n == null || n == 0;
  }
}

class _SaasHeader extends StatelessWidget {
  const _SaasHeader({
    required this.compact,
    this.onOpenLeads,
    this.onOpenClients,
    this.onRefresh,
  });

  final bool compact;
  final VoidCallback? onOpenLeads;
  final VoidCallback? onOpenClients;
  final VoidCallback? onRefresh;

  static const _weekdays = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];
  static const _months = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

  static String _greeting(DateTime now) {
    if (now.hour < 12) return 'Bom dia';
    if (now.hour < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final date =
        '${_weekdays[now.weekday - 1]}, ${now.day} de ${_months[now.month - 1]}';

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          date.toUpperCase(),
          style: GoogleFonts.inter(
            color: AppColors.primarySoft,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${_greeting(now)}. Aqui está a operação da plataforma.',
          style: GoogleFonts.inter(
            color: AppColors.text,
            fontSize: compact ? 20 : 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Novos interessados, empresas ativas, receita e uso em um só lugar.',
          style: GoogleFonts.inter(
            color: AppColors.textMuted,
            fontSize: 13,
            height: 1.45,
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (onRefresh != null)
          IconButton(
            tooltip: 'Atualizar',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            color: AppColors.textMuted,
          ),
        if (onOpenClients != null)
          OutlinedButton.icon(
            onPressed: onOpenClients,
            icon: const Icon(Icons.apartment_rounded, size: 16),
            label: const Text('Empresas'),
          ),
        if (onOpenLeads != null)
          FilledButton.icon(
            onPressed: onOpenLeads,
            icon: const Icon(Icons.person_search_rounded, size: 16),
            label: const Text('Ver leads'),
          ),
      ],
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [titleBlock, const SizedBox(height: 12), actions],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: 16),
        actions,
      ],
    );
  }
}

class _LeadsPanel extends StatelessWidget {
  const _LeadsPanel({
    required this.data,
    required this.wide,
    this.onOpenLeads,
  });

  final _OverviewData data;
  final bool wide;
  final VoidCallback? onOpenLeads;

  @override
  Widget build(BuildContext context) {
    final pending = data.pendingLeadCount;
    final hasPending = (pending ?? 0) > 0;
    final accent = hasPending ? AppColors.warning : AppColors.primary;

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: AppRadius.md,
              ),
              child: Icon(
                hasPending
                    ? Icons.notifications_active_outlined
                    : Icons.inbox_outlined,
                color: accent,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Leads aguardando atendimento',
                style: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          pending == null ? '—' : '$pending',
          style: GoogleFonts.inter(
            color: AppColors.text,
            fontSize: 44,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.5,
            height: 1,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          pending == null
              ? 'Não foi possível carregar os leads agora.'
              : hasPending
                  ? 'Interessados vindos do site esperando contato ou proposta.'
                  : 'Nenhum interessado pendente. Tudo em dia.',
          style: GoogleFonts.inter(
            color: AppColors.textMuted,
            fontSize: 12.5,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _LeadStatPill(
              label: 'Novos',
              value: data.leadCount('new'),
              color: AppColors.warning,
            ),
            _LeadStatPill(
              label: 'Em contato',
              value: data.leadCount('contacted'),
              color: AppColors.accentBlue,
            ),
            _LeadStatPill(
              label: 'Qualificados',
              value: data.leadCount('qualified'),
              color: AppColors.accentPurple,
            ),
            _LeadStatPill(
              label: 'Convertidos',
              value: data.leadCount('won'),
              color: AppColors.success,
            ),
          ],
        ),
        if (onOpenLeads != null) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onOpenLeads,
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: Text(hasPending ? 'Atender leads' : 'Abrir leads'),
          ),
        ],
      ],
    );

    final leads = data.pendingLeads ?? const <Lead>[];
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Mais recentes',
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (onOpenLeads != null && leads.isNotEmpty)
              TextButton(
                onPressed: onOpenLeads,
                child: const Text('Ver todos'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (leads.isEmpty)
          const _QuietEmpty(
            text: 'Quando alguém preencher o formulário do site, aparece aqui.',
          )
        else
          for (final lead in leads)
            _LeadRow(lead: lead, onTap: onOpenLeads),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.xl,
        border: Border.all(
          color: hasPending
              ? AppColors.warning.withValues(alpha: 0.35)
              : AppColors.border,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.07),
            AppColors.surface,
          ],
          stops: const [0, 0.55],
        ),
      ),
      child: wide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 320, child: summary),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: VerticalDivider(
                      width: 1,
                      color: AppColors.borderSubtle,
                    ),
                  ),
                  Expanded(child: list),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 16),
                const Divider(height: 1, color: AppColors.borderSubtle),
                const SizedBox(height: 12),
                list,
              ],
            ),
    );
  }
}

class _LeadStatPill extends StatelessWidget {
  const _LeadStatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label $value',
            style: GoogleFonts.inter(
              color: AppColors.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LeadRow extends StatelessWidget {
  const _LeadRow({required this.lead, this.onTap});

  final Lead lead;
  final VoidCallback? onTap;

  static String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  static String _ago(DateTime? at) {
    if (at == null) return '';
    final diff = DateTime.now().difference(at.toLocal());
    if (diff.inMinutes < 1) return 'agora';
    if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'há ${diff.inHours} h';
    if (diff.inDays < 7) {
      return 'há ${diff.inDays} dia${diff.inDays == 1 ? '' : 's'}';
    }
    return DateFormat('dd/MM').format(at.toLocal());
  }

  static (String, Color) _status(String status) {
    switch (status) {
      case 'contacted':
        return ('Em contato', AppColors.accentBlue);
      case 'qualified':
        return ('Qualificado', AppColors.accentPurple);
      default:
        return ('Novo', AppColors.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor) = _status(lead.status);
    final subtitle = [
      if (lead.company.trim().isNotEmpty) lead.company.trim(),
      if (lead.segment != null && lead.segment!.trim().isNotEmpty)
        lead.segment!.trim(),
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.md,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.surfaceSoft,
              child: Text(
                _initials(lead.name),
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lead.name.trim().isEmpty ? lead.email : lead.name.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      color: AppColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        color: AppColors.textSoft,
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                statusLabel,
                style: GoogleFonts.inter(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 64,
              child: Text(
                _ago(lead.createdAt),
                textAlign: TextAlign.right,
                style: GoogleFonts.inter(
                  color: AppColors.textSoft,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TenantOverview extends StatelessWidget {
  const _TenantOverview({
    required this.data,
    required this.maxWidth,
    required this.onOpenConversations,
    required this.onOpenAutomations,
    this.onOpenWhatsApp,
    this.onOpenTeam,
  });

  final _OverviewData data;
  final double maxWidth;
  final VoidCallback onOpenConversations;
  final VoidCallback onOpenAutomations;
  final VoidCallback? onOpenWhatsApp;
  final VoidCallback? onOpenTeam;

  @override
  Widget build(BuildContext context) {
    final company = (data.overview.tenantName ?? '').trim().isEmpty
        ? 'Sua empresa'
        : data.overview.tenantName!.trim();
    final waiting = data.waitingConversations;
    final flows = data.kpiContaining('fluxo');
    final compact = maxWidth < 720;
    final needsWhatsApp = data.whatsappAccounts.isEmpty && onOpenWhatsApp != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OverviewHeroBanner(
          company: company,
          waiting: waiting,
          onOpenConversations: onOpenConversations,
        ),
        const SizedBox(height: 20),
        _KpiGrid(
          maxWidth: maxWidth,
          items: [
            _KpiSpec(
              label: 'Aguardando atendimento',
              value: '$waiting',
              hint: waiting == 0
                  ? 'Nenhuma conversa aguardando'
                  : 'Conversa${waiting == 1 ? '' : 's'} aguardando resposta',
              accent: AppColors.warning,
              icon: Icons.schedule_rounded,
              onTap: onOpenConversations,
            ),
            _KpiSpec(
              label: 'WhatsApp',
              value: data.whatsappAccounts.isEmpty
                  ? '0'
                  : '${data.whatsappAccounts.where((a) => a.status.toLowerCase() == 'active').length}',
              hint: _whatsAppHint(data),
              accent: data.whatsappAccounts.isEmpty
                  ? AppColors.warning
                  : AppColors.primary,
              icon: Icons.smartphone_rounded,
              onTap: onOpenWhatsApp,
            ),
            _KpiSpec(
              label: 'Uso do plano',
              value: _usageValue(data.subscription),
              hint: _usageHint(data.subscription),
              accent: AppColors.info,
              icon: Icons.show_chart_rounded,
            ),
            _KpiSpec(
              label: 'Automações',
              value: flows?.value ?? '—',
              hint: flows?.helper ?? 'Fluxos no builder',
              accent: AppColors.primary,
              icon: Icons.auto_awesome_motion_rounded,
              onTap: onOpenAutomations,
            ),
          ],
        ),
        if (needsWhatsApp) ...[
          const SizedBox(height: 12),
          _NextStepCard(
            title: 'Conecte o WhatsApp da empresa',
            body:
                'O atendimento no painel começa quando a conta oficial estiver vinculada.',
            actionLabel: 'Abrir WhatsApp',
            icon: Icons.phonelink_setup_rounded,
            onTap: onOpenWhatsApp!,
          ),
        ],
        const SizedBox(height: 16),
        compact
            ? Column(
                children: [
                  _RecentConversationsCard(
                    conversations: data.conversations.take(8).toList(),
                    onOpen: onOpenConversations,
                  ),
                  if (data.overview.recentEvents.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _RecentActivityCard(events: data.overview.recentEvents),
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: _RecentConversationsCard(
                      conversations: data.conversations.take(8).toList(),
                      onOpen: onOpenConversations,
                    ),
                  ),
                  if (data.overview.recentEvents.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 4,
                      child: _RecentActivityCard(
                        events: data.overview.recentEvents,
                      ),
                    ),
                  ],
                ],
              ),
        if (onOpenTeam != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onOpenTeam,
              icon: const Icon(Icons.group_outlined, size: 16),
              label: const Text('Equipe'),
            ),
          ),
        ],
      ],
    );
  }

  static String _whatsAppHint(_OverviewData data) {
    final wa = data.defaultWhatsApp;
    if (wa == null) return 'Vincule a conta oficial';
    if (wa.displayPhoneNumber.isNotEmpty) return wa.displayPhoneNumber;
    if (wa.displayName.isNotEmpty) return wa.displayName;
    return '${data.whatsappAccounts.length} conta(s)';
  }

  static String _usageValue(SubscriptionInfo? sub) {
    if (sub == null) return '—';
    if (sub.monthlyMessageLimit <= 0) return '${sub.usedMessages} msgs';
    return '${sub.usedMessages} de ${sub.monthlyMessageLimit}';
  }

  static String _usageHint(SubscriptionInfo? sub) {
    if (sub?.renewalDate != null) {
      return 'Renova em ${DateFormat('dd/MM/yyyy').format(sub!.renewalDate!)}';
    }
    return 'Uso no período';
  }
}

class _KpiSpec {
  const _KpiSpec({
    required this.label,
    required this.value,
    this.hint,
    required this.accent,
    this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final String? hint;
  final Color accent;
  final IconData? icon;
  final VoidCallback? onTap;
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.items, required this.maxWidth});

  final List<_KpiSpec> items;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final columns = maxWidth >= AppBreakpoints.compactGrid
        ? 4
        : maxWidth >= AppBreakpoints.mobile
            ? 2
            : 1;
    return GridView.builder(
      shrinkWrap: true,
      itemCount: items.length,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: maxWidth < AppBreakpoints.mobile ? 145 : 155,
        crossAxisSpacing: maxWidth < AppBreakpoints.mobile ? 10 : 14,
        mainAxisSpacing: maxWidth < AppBreakpoints.mobile ? 10 : 14,
      ),
      itemBuilder: (context, i) => _KpiCard(spec: items[i]),
    );
  }
}

class _KpiCard extends StatefulWidget {
  const _KpiCard({required this.spec});

  final _KpiSpec spec;

  @override
  State<_KpiCard> createState() => _KpiCardState();
}

class _KpiCardState extends State<_KpiCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: spec.onTap,
        child: AnimatedContainer(
          duration: AppMotion.hoverOf(context),
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment(-0.8, -1),
              end: Alignment(0.9, 1),
              colors: [Color(0xFF192527), Color(0xFF131D20)],
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: _hover && spec.onTap != null
                  ? AppColors.borderInteractive
                  : AppColors.border,
            ),
            boxShadow: AppShadows.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      spec.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: spec.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      spec.icon ?? Icons.insights_rounded,
                      size: 18,
                      color: spec.accent,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                spec.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: 31,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  letterSpacing: -1.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (spec.hint != null && spec.hint!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  spec.hint!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewHeroBanner extends StatelessWidget {
  const _OverviewHeroBanner({
    required this.company,
    required this.waiting,
    required this.onOpenConversations,
  });

  final String company;
  final int waiting;
  final VoidCallback onOpenConversations;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 180 : 210),
      padding: EdgeInsets.all(compact ? 20 : 29),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        border: Border.all(color: const Color(0xFF36584D)),
        gradient: const LinearGradient(
          begin: Alignment(-0.9, -0.2),
          end: Alignment(0.8, 0.8),
          colors: [Color(0xFF182725), Color(0xFF12201E)],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CENTRAL DE ATENDIMENTO',
                  style: GoogleFonts.inter(
                    color: AppColors.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Olá, $company.',
                  style: GoogleFonts.inter(
                    color: AppColors.text,
                    fontSize: compact ? 26 : 33,
                    height: 40 / 33,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  waiting == 0
                      ? 'Seu atendimento em um só lugar. Acompanhe conversas, organize sua operação e tenha controle sobre o que acontece no seu WhatsApp.'
                      : 'Há $waiting conversa${waiting == 1 ? '' : 's'} aguardando resposta. Abra a fila para continuar o atendimento.',
                  style: GoogleFonts.inter(
                    color: const Color(0xFFC0D3CB),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 19),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: onOpenConversations,
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: const Text('Abrir conversas'),
                  ),
                ),
              ],
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 22),
            SizedBox(
              width: 210,
              height: 210,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x2975FFBC)),
                    ),
                  ),
                  Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x2975FFBC)),
                    ),
                  ),
                  const AtendaLogo(height: 72, showWordmark: false),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String body;
  final String actionLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.xl,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.inter(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: GoogleFonts.inter(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 16),
              label: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentConversationsCard extends StatelessWidget {
  const _RecentConversationsCard({
    required this.conversations,
    required this.onOpen,
  });

  final List<Conversation> conversations;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      title: 'Conversas recentes',
      trailing: TextButton(
        onPressed: onOpen,
        child: const Text('Abrir fila'),
      ),
      child: conversations.isEmpty
          ? const _QuietEmpty(text: 'Nenhuma conversa ainda.')
          : Column(
              children: [
                for (final c in conversations)
                  InkWell(
                    onTap: onOpen,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              c.phoneNumber,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 5,
                            child: Text(
                              c.lastMessage.isEmpty
                                  ? 'Sem mensagens'
                                  : c.lastMessage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 72,
                            child: Text(
                              c.formattedUpdatedAt,
                              textAlign: TextAlign.right,
                              style: GoogleFonts.inter(
                                color: AppColors.textSoft,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _TopTenantsCard extends StatelessWidget {
  const _TopTenantsCard({required this.items, this.onOpenClients});

  final List<DashboardTopTenantModel> items;
  final VoidCallback? onOpenClients;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      title: 'Empresas com maior uso',
      trailing: onOpenClients == null
          ? null
          : TextButton(
              onPressed: onOpenClients,
              child: const Text('Ver empresas'),
            ),
      child: items.isEmpty
          ? const _QuietEmpty(
              text: 'Nenhum uso de mensagens no período atual.',
            )
          : Column(
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.tenantName.isNotEmpty
                                    ? item.tenantName
                                    : item.tenantId,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (item.plan.isNotEmpty)
                                    operationPlanLabel(item.plan),
                                  if (item.status.isNotEmpty)
                                    operationStatusLabel(item.status),
                                ].join(' · '),
                                style: GoogleFonts.inter(
                                  color: AppColors.textSoft,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${item.usedMessages} msgs',
                          style: GoogleFonts.inter(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({required this.events});

  final List<DashboardRecentEventModel> events;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      title: 'Atividade recente',
      child: events.isEmpty
          ? const _QuietEmpty(text: 'Nenhum evento recente.')
          : Column(
              children: [
                for (final e in events.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Icon(
                            Icons.circle,
                            size: 6,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.summary,
                                style: GoogleFonts.inter(
                                  color: AppColors.text,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                              if (e.createdAt != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat('dd/MM HH:mm')
                                      .format(e.createdAt!.toLocal()),
                                  style: GoogleFonts.inter(
                                    color: AppColors.textSoft,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.xl,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _QuietEmpty extends StatelessWidget {
  const _QuietEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Text(
        text,
        style: GoogleFonts.inter(
          color: AppColors.textMuted,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppPageInsets.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bone(width: 120, height: 12),
          const SizedBox(height: 10),
          _bone(width: 280, height: 22),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _bone(height: 88, radius: 10)),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _bone(height: 180, radius: 12)),
              const SizedBox(width: 12),
              Expanded(child: _bone(height: 180, radius: 12)),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _bone({
    double? width,
    required double height,
    double radius = 8,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.border),
      ),
    );
  }
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduce(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.page,
      curve: AppMotion.pageCurve,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
