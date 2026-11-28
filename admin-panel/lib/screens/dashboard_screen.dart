import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/conversation.dart';
import '../models/conversation_group.dart';
import '../services/auth_service.dart';
import '../services/conversation_group_service.dart';
import '../services/conversation_service.dart';
import '../services/tenant_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/conversation_list.dart';
import '../widgets/premium_ui.dart';
import '../widgets/tenant_context_badge.dart';
import '../widgets/ui_audit_overlay.dart';
import '../widgets/ui_kit.dart';
import 'actions_screen.dart';
import 'backoffice_screen.dart';
import 'billing_hub_screen.dart';
import 'billing_plan_screen.dart';
import 'conversation_detail_screen.dart';
import 'groups_screen.dart';
import 'orders_screen.dart';
import 'overview_screen.dart';
import 'quick_replies_screen.dart';
import 'settings_screen.dart';
import 'team_screen.dart';
import 'template_dispatch_screen.dart';
import 'campaigns_screen.dart';
import 'whatsapp_connection_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const String _navHome = 'home';
  static const String _navConversations = 'conversations';
  static const String _navAutomations = 'automations';
  static const String _navActions = 'actions';
  static const String _navClients = 'clients';
  static const String _navBilling = 'billing';
  static const String _navBillingPlan = 'billing_plan';
  static const String _navTemplates = 'templates';
  static const String _navCampaigns = 'campaigns';
  static const String _navWhatsApp = 'whatsapp';
  static const String _navTeam = 'team';
  static const String _navGroups = 'groups';
  static const String _navQuickReplies = 'quick_replies';
  static const String _navOrders = 'orders';
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late Future<List<Conversation>> _futureConversations;
  List<Conversation> _allConversations = <Conversation>[];
  List<Conversation> _filteredConversations = <Conversation>[];
  List<ConversationGroup> _groups = <ConversationGroup>[];
  Conversation? _selectedConversation;
  String _selectedNav = _navHome;
  String _clientsView = 'tenants';
  String _conversationFilter = 'all';
  final TextEditingController _searchCtrl = TextEditingController();
  bool _sidebarCollapsed = false;
  String? _workspaceDisplayName;

  static const AppSidebarItem _overviewItem = AppSidebarItem(
    id: _navHome,
    label: 'Visão geral',
    icon: Icons.home_rounded,
    section: 'Operação',
    helper: 'Resumo operacional do dia',
  );

  List<AppSidebarItem> get _sidebarItems {
    final caps = authService.capabilities;
    final isSuper = authService.isSuperadmin;

    if (isSuper) {
      return <AppSidebarItem>[
        _overviewItem,
        const AppSidebarItem(
          id: _navConversations,
          label: 'Conversas',
          icon: Icons.chat_bubble_rounded,
          section: 'Operação',
          helper: 'Atendimento, histórico e fila de resposta',
        ),
        const AppSidebarItem(
          id: _navOrders,
          label: 'Pedidos',
          icon: Icons.receipt_long_rounded,
          section: 'Operação',
          helper: 'Pedidos do WhatsApp da empresa selecionada',
        ),
        const AppSidebarItem(
          id: _navClients,
          label: 'Clientes',
          icon: Icons.business_rounded,
          helper: 'Empresas, usuários e números de WhatsApp',
        ),
        const AppSidebarItem(
          id: _navBilling,
          label: 'Cobrança',
          icon: Icons.credit_card_rounded,
          helper: 'Planos, uso mensal e assinatura',
        ),
      ];
    }

    if (caps.isAgentOnly) {
      return <AppSidebarItem>[
        _overviewItem,
        const AppSidebarItem(
          id: _navConversations,
          label: 'Conversas',
          icon: Icons.chat_bubble_rounded,
          section: 'Operação',
          helper: 'Atendimento, histórico e fila de resposta',
        ),
        AppSidebarItem(
          id: _navOrders,
          label: 'Pedidos',
          icon: Icons.receipt_long_rounded,
          section: 'Operação',
          helper: 'Pedidos do WhatsApp e status',
          visible: caps.canViewOrders,
        ),
        AppSidebarItem(
          id: _navQuickReplies,
          label: 'Respostas rápidas',
          icon: Icons.flash_on_rounded,
          section: 'Atendimento',
          helper: 'Atalhos pessoais para o compositor',
          visible: caps.canManageQuickReplies,
        ),
      ];
    }

    return <AppSidebarItem>[
      _overviewItem,
      const AppSidebarItem(
        id: _navConversations,
        label: 'Conversas',
        icon: Icons.chat_bubble_rounded,
        section: 'Operação',
        helper: 'Atendimento, histórico e fila de resposta',
      ),
      AppSidebarItem(
        id: _navOrders,
        label: 'Pedidos',
        icon: Icons.receipt_long_rounded,
        section: 'Operação',
        helper: 'Pedidos do WhatsApp, status e catálogo de produtos',
        visible: caps.canViewOrders,
      ),
      AppSidebarItem(
        id: _navAutomations,
        label: 'Automações',
        icon: Icons.auto_awesome_motion_rounded,
        section: 'Automação',
        helper: 'Monte etapas, respostas e simulações do chatbot',
        visible: caps.canManageAutomations,
      ),
      AppSidebarItem(
        id: _navActions,
        label: 'Ações',
        icon: Icons.bolt_rounded,
        section: 'Automação',
        helper: 'Gerencie ações reutilizáveis: imagens, links, requisições HTTP',
        visible: caps.canManageActions,
      ),
      AppSidebarItem(
        id: _navTemplates,
        label: 'Templates',
        icon: Icons.campaign_rounded,
        section: 'Automação',
        helper: 'Criar modelos Meta, ver status e disparar testes',
        visible: caps.canManageTemplates,
      ),
      AppSidebarItem(
        id: _navCampaigns,
        label: 'Campanhas',
        icon: Icons.send_and_archive_rounded,
        section: 'Automação',
        helper: 'Disparo em massa com templates aprovados e importação XLSX',
        visible: caps.canManageTemplates,
      ),
      AppSidebarItem(
        id: _navGroups,
        label: 'Grupos',
        icon: Icons.groups_rounded,
        section: 'Atendimento',
        helper: 'Filas e equipes de atendimento',
        visible: caps.canManageGroups,
      ),
      AppSidebarItem(
        id: _navQuickReplies,
        label: 'Respostas rápidas',
        icon: Icons.flash_on_rounded,
        section: 'Atendimento',
        helper: 'Atalhos para o compositor',
        visible: caps.canManageQuickReplies,
      ),
      AppSidebarItem(
        id: _navWhatsApp,
        label: 'WhatsApp',
        icon: Icons.phonelink_setup_rounded,
        section: 'Configuração',
        helper: 'Conectar número, coexistência e contas da empresa',
        visible: caps.canManageWhatsApp,
      ),
      AppSidebarItem(
        id: _navTeam,
        label: 'Equipe',
        icon: Icons.group_rounded,
        section: 'Configuração',
        helper: 'Convide atendentes e gerentes da empresa',
        visible: caps.canManageTeam,
      ),
      AppSidebarItem(
        id: _navBillingPlan,
        label: 'Plano e cobrança',
        icon: Icons.credit_card_rounded,
        section: 'Configuração',
        helper: 'Plano atual, uso e portal de pagamento',
        visible: caps.canManageBilling,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _futureConversations = _loadConversations();
    _loadGroups();
    _loadWorkspaceName();
    authService.addListener(_onAuthChanged);
  }

  void _onAuthChanged() {
    _loadWorkspaceName();
  }

  @override
  void dispose() {
    authService.removeListener(_onAuthChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWorkspaceName() async {
    final friendly = authService.activeTenantDisplayName?.trim();
    if (friendly != null && friendly.isNotEmpty) {
      if (mounted) setState(() => _workspaceDisplayName = friendly);
      return;
    }
    final tenantId = authService.tenantId?.trim();
    if (tenantId == null || tenantId.isEmpty) return;
    try {
      final settings = await tenantService.fetchTenantSettings(tenantId);
      final name = settings.tenantName.trim();
      if (!mounted) return;
      setState(() {
        _workspaceDisplayName =
            name.isNotEmpty ? name : _humanizeTenantId(tenantId);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _workspaceDisplayName = _humanizeTenantId(tenantId));
    }
  }

  static String _humanizeTenantId(String tenantId) {
    final parts = tenantId
        .split(RegExp(r'[_\-]+'))
        .where((p) => p.isNotEmpty)
        .map(
          (p) =>
              '${p[0].toUpperCase()}${p.length > 1 ? p.substring(1).toLowerCase() : ''}',
        )
        .toList();
    return parts.isEmpty ? tenantId : parts.join(' ');
  }

  Future<void> _loadGroups() async {
    if (authService.isSuperadmin) return;
    try {
      final groups = await conversationGroupService.listGroups();
      if (!mounted) return;
      setState(() => _groups = groups);
    } catch (_) {}
  }

  Future<List<Conversation>> _loadConversations() async {
    final data = await conversationService.fetchConversations();
    if (!mounted) return data;
    setState(() {
      _allConversations = data;
      _applyFilter(_searchCtrl.text);
    });
    return data;
  }

  void _refreshConversations() {
    final future = _loadConversations();
    setState(() {
      _futureConversations = future;
    });
    _loadGroups();
  }

  void _applyFilter(String query) {
    final normalized = query.trim().toLowerCase();
    final me = authService.currentUser?.userId;
    _filteredConversations = _allConversations.where((conversation) {
      final matchesQuery = normalized.isEmpty ||
          conversation.phoneNumber.toLowerCase().contains(normalized) ||
          conversation.lastMessage.toLowerCase().contains(normalized);
      return matchesQuery && _matchesConversationFilter(conversation, me);
    }).toList();
  }

  bool _matchesConversationFilter(Conversation conversation, String? me) {
    final filter = _conversationFilter;
    if (filter == 'all') return true;
    if (filter == 'mine') {
      return me != null &&
          me.isNotEmpty &&
          conversation.assignedUserId == me;
    }
    if (filter == 'ai') {
      return conversation.isAssignedToAi ||
          conversation.assignmentMode.toLowerCase() == 'ai';
    }
    if (filter.startsWith('group:')) {
      final groupId = filter.substring('group:'.length);
      return conversation.groupId == groupId;
    }
    return switch (filter) {
      'pending' =>
        conversation.unreadCount > 0 || conversation.humanHandoffPending,
      'human' =>
        !conversation.isAssignedToAi || conversation.humanHandoffPending,
      _ => true,
    };
  }

  void _setConversationFilter(String filter) {
    setState(() {
      _conversationFilter = filter;
      _applyFilter(_searchCtrl.text);
    });
  }

  void _onSearchChanged(String value) {
    setState(() => _applyFilter(value));
  }

  void _openClientsView(String view) {
    _selectNav(_navClients);
    setState(() => _clientsView = view);
  }

  void _selectNav(String navId) {
    setState(() {
      if (navId == _navClients) _clientsView = 'tenants';
      _selectedNav = navId;
      if (navId != _navConversations) {
        _selectedConversation = null;
        _sidebarCollapsed = false;
      }
    });
    if (navId == _navConversations) {
      _refreshConversations();
    }
  }

  void _onConversationUpdated(Conversation updated) {
    setState(() {
      final idx = _allConversations.indexWhere((c) => c.id == updated.id);
      if (idx >= 0) {
        _allConversations[idx] = updated;
      }
      if (_selectedConversation?.id == updated.id) {
        _selectedConversation = updated;
      }
      _applyFilter(_searchCtrl.text);
    });
  }

  Future<void> _openConversation(Conversation conversation) async {
    if (AppBreakpoints.useInboxSplit(context)) {
      setState(() {
        _selectedConversation = conversation;
        _sidebarCollapsed = true;
      });
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConversationDetailScreen(
          conversation: conversation,
          onConversationUpdated: _onConversationUpdated,
        ),
      ),
    );
    _refreshConversations();
  }

  void _closeConversation() {
    setState(() {
      _selectedConversation = null;
      _sidebarCollapsed = false;
    });
    _refreshConversations();
  }

  void _onSidebarCollapsedChanged(bool collapsed) {
    setState(() => _sidebarCollapsed = collapsed);
  }

  void _logout() {
    authService.logout();
    widget.onLogout();
  }

  Widget _buildSidebar({required bool fillWidth}) {
    final user = authService.currentUser;
    return AppSidebar(
      fillWidth: fillWidth,
      collapsed: fillWidth ? false : _sidebarCollapsed,
      onCollapsedChanged: fillWidth ? null : _onSidebarCollapsedChanged,
      items: _sidebarItems,
      selectedId: _selectedNav,
      onNavItemTap: (id) {
        if (fillWidth) {
          Navigator.of(context).maybePop();
        }
        _selectNav(id);
      },
      onHomeTap: () {
        if (fillWidth) {
          Navigator.of(context).maybePop();
        }
        _selectNav(_navHome);
      },
      homeSelected: _selectedNav == _navHome,
      userEmail: user?.email ?? 'admin@empresa.local',
      userRole: user?.role,
      activeTenantLabel: _workspaceDisplayName ??
          authService.activeTenantDisplayName ??
          _humanizeTenantId(authService.tenantId ?? ''),
      onLogout: _logout,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authService,
      builder: (context, _) {
        final persistentSidebar = AppBreakpoints.usePersistentSidebar(context);

        final scaffold = Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.background,
          drawer: persistentSidebar
              ? null
              : Drawer(
                  backgroundColor: AppColors.sidebar,
                  width: AppLayout.sidebarDrawer,
                  child: _buildSidebar(fillWidth: true),
                ),
          body: SafeArea(
            child: Row(
              children: [
                if (persistentSidebar) _buildSidebar(fillWidth: false),
                Expanded(
                  child: Container(
                    color: AppColors.background,
                    child: Column(
                      children: [
                        // Conversas tem título próprio (evita duplicar no mobile).
                        if (_selectedNav != _navConversations)
                          _ShellHeader(
                            title: _pageTitle,
                            subtitle: _pageSubtitle,
                            onMenuTap: persistentSidebar
                                ? null
                                : () =>
                                    _scaffoldKey.currentState?.openDrawer(),
                          ),
                        Expanded(
                          child: AppPageSwitcher(
                            pageKey: _selectedNav,
                            child: _buildCurrentPage(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        if (!kUiAudit) return scaffold;
        return Stack(
          children: [
            scaffold,
            const Positioned(
              left: 228,
              bottom: 10,
              child: UiAuditOverlay(),
            ),
          ],
        );
      },
    );
  }

  String get _pageTitle {
    switch (_selectedNav) {
      case _navConversations:
        return 'Conversas';
      case _navAutomations:
        return 'Automações';
      case _navActions:
        return 'Ações';
      case _navTemplates:
        return 'Templates';
      case _navCampaigns:
        return 'Campanhas';
      case _navWhatsApp:
        return 'WhatsApp';
      case _navTeam:
        return 'Equipe';
      case _navGroups:
        return 'Grupos';
      case _navQuickReplies:
        return 'Respostas rápidas';
      case _navOrders:
        return 'Pedidos';
      case _navClients:
        return 'Clientes';
      case _navBilling:
        return 'Cobrança';
      case _navBillingPlan:
        return 'Plano e cobrança';
      case _navHome:
      default:
        return 'Visão geral';
    }
  }

  String get _pageSubtitle {
    switch (_selectedNav) {
      case _navHome:
        return 'Seu resumo operacional do dia.';
      case _navConversations:
        return 'Gerencie sua fila e acompanhe cada atendimento.';
      case _navAutomations:
        return 'Organize a jornada do cliente em etapas, mensagens e respostas de um jeito simples de editar.';
      case _navActions:
        return 'Cadastre ações reutilizáveis — imagens, links, requisições HTTP e mais — para usar nos fluxos.';
      case _navTemplates:
        return 'Crie modelos oficiais da Meta, acompanhe PENDING/APPROVED e dispare testes.';
      case _navCampaigns:
        return 'Gerencie campanhas WhatsApp, acompanhe entregas e analise resultados.';
      case _navWhatsApp:
        return 'Conecte o WhatsApp Business da sua empresa e configure a coexistência.';
      case _navTeam:
        return 'Convide atendentes e gerentes para operar o painel da sua empresa.';
      case _navGroups:
        return 'Organize filas de atendimento e associe membros da equipe.';
      case _navQuickReplies:
        return 'Crie atalhos pessoais para inserir texto no compositor (sem enviar).';
      case _navOrders:
        return 'Acompanhe os pedidos feitos pelo WhatsApp, atualize o status e mantenha o catálogo em dia.';
      case _navClients:
        return 'Acompanhe empresas, usuários, números de WhatsApp e o contexto ativo do SaaS.';
      case _navBilling:
        return 'Gerencie plano, uso, cobrança e saúde financeira da operação.';
      case _navBillingPlan:
        return 'Veja o plano Atende Ai, uso do mês e custos Meta separados.';
      default:
        return 'Seu resumo operacional do dia.';
    }
  }

  Widget _buildCurrentPage() {
    switch (_selectedNav) {
      case _navConversations:
        return _buildConversationsPage();
      case _navAutomations:
        return KeyedSubtree(
          key: ValueKey<String>('automations-${authService.tenantId}'),
          child: const SettingsScreen(embedded: true),
        );
      case _navActions:
        return KeyedSubtree(
          key: ValueKey<String>('actions-${authService.tenantId}'),
          child: const ActionsScreen(),
        );
      case _navTemplates:
        return KeyedSubtree(
          key: ValueKey<String>('templates-${authService.tenantId}'),
          child: const TemplateDispatchScreen(),
        );
      case _navCampaigns:
        return KeyedSubtree(
          key: ValueKey<String>('campaigns-${authService.tenantId}'),
          child: CampaignsScreen(
            onOpenBilling: () => setState(() => _selectedNav = _navBillingPlan),
          ),
        );
      case _navWhatsApp:
        return KeyedSubtree(
          key: ValueKey<String>('whatsapp-${authService.tenantId}'),
          child: const WhatsAppConnectionScreen(),
        );
      case _navTeam:
        return KeyedSubtree(
          key: ValueKey<String>('team-${authService.tenantId}'),
          child: const TeamScreen(),
        );
      case _navGroups:
        return KeyedSubtree(
          key: ValueKey<String>('groups-${authService.tenantId}'),
          child: const GroupsScreen(),
        );
      case _navQuickReplies:
        return KeyedSubtree(
          key: ValueKey<String>('quick-replies-${authService.tenantId}'),
          child: const QuickRepliesScreen(),
        );
      case _navOrders:
        return KeyedSubtree(
          key: ValueKey<String>('orders-${authService.tenantId}'),
          child: const OrdersScreen(),
        );
      case _navClients:
        return KeyedSubtree(
          key: ValueKey<String>('clients-$_clientsView'),
          child: BackofficeScreen(
            embedded: true,
            initialAdminView: _clientsView,
            onLogout: _logout,
            onOpenTenantFlows: () => _selectNav(_navAutomations),
          ),
        );
      case _navBilling:
        return KeyedSubtree(
          key: ValueKey<String>('billing-${authService.tenantId}'),
          child: BillingHubScreen(
            onOpenBackoffice:
                authService.isSuperadmin ? () => _selectNav(_navClients) : null,
          ),
        );
      case _navBillingPlan:
        return KeyedSubtree(
          key: ValueKey<String>('billing-plan-${authService.tenantId}'),
          child: const BillingPlanScreen(),
        );
      default:
        return KeyedSubtree(
          key: ValueKey<String>('home-${authService.tenantId}'),
          child: OverviewScreen(
            onOpenConversations: () => _selectNav(_navConversations),
            onOpenAutomations: () => _selectNav(_navAutomations),
            onOpenWhatsApp: authService.isSuperadmin
                ? () => _selectNav(_navClients)
                : (authService.capabilities.canManageWhatsApp
                    ? () => _selectNav(_navWhatsApp)
                    : null),
            onOpenTeam: authService.capabilities.canManageTeam
                ? () => _selectNav(_navTeam)
                : null,
            onOpenBilling: authService.isSuperadmin
                ? () => _selectNav(_navBilling)
                : (authService.capabilities.canManageBilling
                    ? () => _selectNav(_navBillingPlan)
                    : null),
            onOpenClients:
                authService.isSuperadmin ? () => _selectNav(_navClients) : null,
            onOpenLeads: authService.isSuperadmin
                ? () => _openClientsView('leads')
                : null,
          ),
        );
    }
  }

  Widget _buildConversationsPage() {
    final split = AppBreakpoints.useInboxSplit(context);
    final filters = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        PremiumFilterChip(
          label: 'Todas',
          selected: _conversationFilter == 'all',
          onTap: () => _setConversationFilter('all'),
        ),
        PremiumFilterChip(
          label: 'Minhas',
          icon: Icons.person_outline_rounded,
          selected: _conversationFilter == 'mine',
          onTap: () => _setConversationFilter('mine'),
        ),
        PremiumFilterChip(
          label: 'IA',
          icon: Icons.auto_awesome_rounded,
          selected: _conversationFilter == 'ai',
          onTap: () => _setConversationFilter('ai'),
        ),
        for (final group in _groups)
          PremiumFilterChip(
            label: group.name,
            icon: Icons.groups_rounded,
            selected: _conversationFilter == 'group:${group.id}',
            onTap: () => _setConversationFilter('group:${group.id}'),
          ),
      ],
    );

    final listPane = ColoredBox(
      color: AppColors.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 15, 15, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Caixa de entrada',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Atualizar',
                      visualDensity: VisualDensity.compact,
                      onPressed: _refreshConversations,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Buscar conversa',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    filled: true,
                    fillColor: Color(0xFF111A1C),
                  ),
                ),
                const SizedBox(height: 12),
                filters,
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: FutureBuilder<List<Conversation>>(
              future: _futureConversations,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return AppEmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Não foi possível carregar as conversas',
                    message: snapshot.error.toString(),
                    action: FilledButton.icon(
                      onPressed: _refreshConversations,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Tentar novamente'),
                    ),
                  );
                }
                if (_filteredConversations.isEmpty) {
                  return PremiumEmptyPanel(
                    icon: _searchCtrl.text.trim().isEmpty
                        ? Icons.mark_chat_unread_outlined
                        : Icons.search_off_rounded,
                    title: _searchCtrl.text.trim().isEmpty
                        ? 'Nenhuma conversa nesta fila'
                        : 'Nada encontrado',
                    description: _searchCtrl.text.trim().isEmpty
                        ? 'As conversas aparecem aqui assim que chegarem mensagens no WhatsApp.'
                        : 'Ajuste a busca ou escolha outro filtro para localizar a conversa.',
                    accent: AppColors.primary,
                  );
                }
                return ConversationList(
                  conversations: _filteredConversations,
                  selectedId: _selectedConversation?.id,
                  onSelectConversation: _openConversation,
                );
              },
            ),
          ),
        ],
      ),
    );

    final chatBody = !split
        ? listPane
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: AppLayout.inboxWidth, child: listPane),
              const VerticalDivider(width: 1, color: AppColors.border),
              Expanded(
                child: _selectedConversation == null
                    ? const _ConversationsEmptyState()
                    : ConversationDetailScreen(
                        key: ValueKey<String>(_selectedConversation!.id),
                        conversation: _selectedConversation!,
                        embedded: true,
                        onClose: _closeConversation,
                        onConversationUpdated: _onConversationUpdated,
                      ),
              ),
            ],
          );

    final showMenu = !AppBreakpoints.usePersistentSidebar(context);

    return Padding(
      padding: AppPageInsets.of(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showMenu)
                IconButton(
                  tooltip: 'Menu',
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  icon: const Icon(Icons.menu_rounded, color: AppColors.text),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Conversas',
                      style: GoogleFonts.inter(
                        color: AppColors.text,
                        fontSize: MediaQuery.sizeOf(context).width <
                                AppBreakpoints.mobile
                            ? 25
                            : 30,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Gerencie sua fila e acompanhe cada atendimento.',
                      style: GoogleFonts.inter(
                        color: AppColors.textMuted,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Atualizar',
                onPressed: _refreshConversations,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.textMuted,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.xl,
                border: Border.all(color: AppColors.border),
                boxShadow: AppShadows.surface,
              ),
              child: ClipRRect(
                borderRadius: AppRadius.xl,
                child: chatBody,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationsEmptyState extends StatelessWidget {
  const _ConversationsEmptyState();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF10191B),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: const Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.forum_outlined,
                  size: 36,
                  color: AppColors.textSoft,
                ),
                SizedBox(height: 16),
                Text(
                  'Nenhuma conversa selecionada',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Selecione uma conversa ao lado para visualizar as mensagens e continuar o atendimento.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    height: 1.45,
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

class _ShellHeader extends StatelessWidget {
  const _ShellHeader({
    required this.title,
    required this.subtitle,
    this.onMenuTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onMenuTap;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final topbarH = width < AppBreakpoints.mobile
        ? AppLayout.topbarMobile
        : (width < AppBreakpoints.drawer
            ? AppLayout.topbarTablet
            : AppLayout.topbarDesktop);

    return Container(
      constraints: BoxConstraints(minHeight: topbarH),
      padding: EdgeInsets.symmetric(
        horizontal: width < AppBreakpoints.mobile ? 16 : 28,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: AppColors.topbar,
        border: Border(
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          final titleColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: compact ? 18 : 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: compact ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ],
          );

          final menuButton = onMenuTap == null
              ? null
              : IconButton(
                  tooltip: 'Menu',
                  onPressed: onMenuTap,
                  icon: const Icon(Icons.menu_rounded, color: AppColors.text),
                );
          final companyChip =
              authService.isSuperadmin ? const TenantContextBadge() : null;

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (menuButton != null) menuButton,
                    Expanded(child: titleColumn),
                  ],
                ),
                if (companyChip != null) ...[
                  const SizedBox(height: 14),
                  companyChip,
                ],
              ],
            );
          }

          return Row(
            children: [
              if (menuButton != null) menuButton,
              Expanded(child: titleColumn),
              if (companyChip != null) ...[
                const SizedBox(width: 16),
                Flexible(child: companyChip),
              ],
            ],
          );
        },
      ),
    );
  }
}
