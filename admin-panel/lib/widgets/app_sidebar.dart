import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';
import 'atenda_logo.dart';

String _humanizeRoleLabel(String? role) {
  final normalized = (role ?? '').trim().toLowerCase();
  if (normalized.contains('system')) return 'Administrador do sistema';
  if (normalized.contains('super')) return 'Superadministrador';
  if (normalized.contains('owner')) return 'Admin da empresa';
  if (normalized.contains('manager')) return 'Gerente';
  if (normalized.contains('agent')) return 'Atendente';
  return 'Usuário';
}

class AppSidebarItem {
  const AppSidebarItem({
    required this.id,
    required this.label,
    required this.icon,
    this.section,
    this.helper,
    this.visible = true,
  });

  final String id;
  final String label;
  final IconData icon;
  final String? section;
  final String? helper;
  final bool visible;
}

class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onNavItemTap,
    required this.userEmail,
    required this.onLogout,
    this.userRole,
    this.activeTenantLabel,
    this.onHomeTap,
    this.homeSelected = false,
    this.fillWidth = false,
    this.collapsed = false,
    this.onCollapsedChanged,
  });

  final List<AppSidebarItem> items;
  final String selectedId;
  final ValueChanged<String> onNavItemTap;
  final String userEmail;
  final VoidCallback onLogout;
  final String? userRole;
  final String? activeTenantLabel;
  final VoidCallback? onHomeTap;
  final bool homeSelected;
  final bool fillWidth;
  final bool collapsed;
  final ValueChanged<bool>? onCollapsedChanged;

  List<Widget> _buildNavChildren({
    required List<AppSidebarItem> visibleItems,
    required String selectedId,
    required bool rail,
    required ValueChanged<String> onNavItemTap,
  }) {
    final children = <Widget>[];
    String? lastSection;
    var sawSection = false;

    for (final item in visibleItems) {
      final section = item.section?.trim();
      final hasSection = section != null && section.isNotEmpty;
      if (hasSection && section != lastSection) {
        sawSection = true;
        lastSection = section;
        if (!rail) {
          children.add(
            Padding(
              padding: EdgeInsets.fromLTRB(11, children.isEmpty ? 0 : 16, 11, 6),
              child: Text(
                section.toUpperCase(),
                style: GoogleFonts.inter(
                  color: AppColors.textSoft,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.3,
                ),
              ),
            ),
          );
        } else if (children.isNotEmpty) {
          children.add(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              child: Divider(height: 1, color: AppColors.border),
            ),
          );
        }
      } else if (!hasSection && !sawSection && children.isEmpty && !rail) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 0, 11, 6),
            child: Text(
              'PRINCIPAL',
              style: GoogleFonts.inter(
                color: AppColors.textSoft,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
              ),
            ),
          ),
        );
      }

      children.add(
        _SidebarNavItem(
          item: item,
          selected: item.id == selectedId,
          collapsed: rail,
          onTap: () => onNavItemTap(item.id),
        ),
      );
    }
    return children;
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = items.where((item) => item.visible).toList();
    final rail = !fillWidth && collapsed;
    final width = fillWidth
        ? double.infinity
        : AppLayout.sidebarWidth(context, collapsed: rail);

    return AnimatedContainer(
      duration: AppMotion.sidebarOf(context),
      curve: AppMotion.sidebarCurve,
      width: width,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(
          right: BorderSide(color: AppColors.border),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          rail ? 10 : 14,
          rail ? 20 : 25,
          rail ? 10 : 14,
          14,
        ),
        child: Column(
          children: [
            _SidebarBrand(
              selected: homeSelected,
              onTap: onHomeTap,
              collapsed: rail,
            ),
            if (!rail) ...[
              const SizedBox(height: 8),
              _WorkspaceCard(
                tenantLabel: activeTenantLabel,
                role: userRole,
              ),
              const SizedBox(height: 19),
            ] else
              const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _buildNavChildren(
                    visibleItems: visibleItems,
                    selectedId: selectedId,
                    rail: rail,
                    onNavItemTap: onNavItemTap,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.border),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  children: [
                    if (!fillWidth && onCollapsedChanged != null)
                      _CollapseButton(
                        collapsed: rail,
                        onTap: () => onCollapsedChanged!(!collapsed),
                      ),
                    if (!fillWidth && onCollapsedChanged != null)
                      const SizedBox(height: 8),
                    _UserFooter(
                      email: userEmail,
                      role: userRole,
                      tenantLabel: activeTenantLabel,
                      onLogout: onLogout,
                      collapsed: rail,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({this.tenantLabel, this.role});

  final String? tenantLabel;
  final String? role;

  @override
  Widget build(BuildContext context) {
    final tenant = (tenantLabel ?? '').trim();
    final title = tenant.isEmpty || tenant.toLowerCase() == 'default'
        ? 'Espaço de trabalho'
        : tenant;
    final subtitle = role != null && role!.trim().isNotEmpty
        ? _humanizeRoleLabel(role)
        : 'Contexto ativo';
    final initials = title.isNotEmpty
        ? title
            .split(RegExp(r'\s+'))
            .where((p) => p.isNotEmpty)
            .take(2)
            .map((p) => p[0].toUpperCase())
            .join()
        : 'AA';

    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.workspace,
        borderRadius: AppRadius.lg,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: AppRadius.sm,
              gradient: AppGradients.brandFold,
            ),
            child: Text(
              initials,
              style: GoogleFonts.inter(
                color: AppColors.onPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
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

class _CollapseButton extends StatefulWidget {
  const _CollapseButton({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_CollapseButton> createState() => _CollapseButtonState();
}

class _CollapseButtonState extends State<_CollapseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.collapsed ? 'Expandir menu' : 'Recolher menu';
    return Tooltip(
      message: label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          key: ValueKey<String>(
            widget.collapsed ? 'sidebar-expand' : 'sidebar-collapse',
          ),
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: AnimatedContainer(
            duration: AppMotion.hoverOf(context),
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 42),
            padding: EdgeInsets.symmetric(
              horizontal: widget.collapsed ? 0 : 11,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: _hovered ? AppColors.navHover : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(
                color: _hovered ? AppColors.borderInteractive : Colors.transparent,
              ),
            ),
            child: widget.collapsed
                ? const Center(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textMuted,
                      size: 20,
                    ),
                  )
                : Row(
                    children: [
                      Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.textMuted,
                        size: AppLayout.iconNavigation,
                      ),
                      const SizedBox(width: 11),
                      Text(
                        label,
                        style: GoogleFonts.inter(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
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

class _SidebarBrand extends StatefulWidget {
  const _SidebarBrand({
    this.onTap,
    required this.selected,
    required this.collapsed,
  });

  final VoidCallback? onTap;
  final bool selected;
  final bool collapsed;

  @override
  State<_SidebarBrand> createState() => _SidebarBrandState();
}

class _SidebarBrandState extends State<_SidebarBrand> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final mark = AtendaLogo(
      height: widget.collapsed ? 36 : 40,
      showWordmark: !widget.collapsed,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(widget.collapsed ? 0 : 10, 0, widget.collapsed ? 0 : 10, 18),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: AppRadius.md,
          child: AnimatedOpacity(
            duration: AppMotion.hoverOf(context),
            opacity: _hovered || widget.selected ? 1 : 0.96,
            child: Align(
              alignment:
                  widget.collapsed ? Alignment.center : Alignment.centerLeft,
              child: mark,
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.collapsed,
  });

  final AppSidebarItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool collapsed;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final tip = widget.collapsed
        ? widget.item.label
        : (widget.item.helper?.trim().isNotEmpty == true
            ? widget.item.helper!.trim()
            : widget.item.label);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: Tooltip(
          message: tip,
          waitDuration: const Duration(milliseconds: 400),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(9),
            child: AnimatedContainer(
              duration: AppMotion.hoverOf(context),
              constraints: const BoxConstraints(minHeight: 42),
              padding: EdgeInsets.symmetric(
                horizontal: widget.collapsed ? 0 : 11,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.navActive
                    : (_hovering ? AppColors.navHover : Colors.transparent),
                borderRadius: BorderRadius.circular(9),
              ),
              child: widget.collapsed
                  ? Center(
                      child: Icon(
                        widget.item.icon,
                        size: AppLayout.iconNavigation,
                        color: selected
                            ? AppColors.primary
                            : AppColors.textMuted,
                      ),
                    )
                  : Row(
                      children: [
                        Icon(
                          widget.item.icon,
                          size: AppLayout.iconNavigation,
                          color: selected
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            widget.item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              color: selected
                                  ? AppColors.primary
                                  : (_hovering
                                      ? AppColors.text
                                      : AppColors.textMuted),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserFooter extends StatelessWidget {
  const _UserFooter({
    required this.email,
    required this.onLogout,
    required this.collapsed,
    this.role,
    this.tenantLabel,
  });

  final String email;
  final String? role;
  final String? tenantLabel;
  final VoidCallback onLogout;
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final seed = email.isNotEmpty ? email[0].toUpperCase() : 'A';
    final avatar = Container(
      width: collapsed ? 34 : 34,
      height: collapsed ? 34 : 34,
      decoration: BoxDecoration(
        borderRadius: AppRadius.sm,
        color: AppColors.infoSurface,
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: Text(
        seed,
        style: GoogleFonts.inter(
          color: AppColors.info,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (collapsed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(message: email, child: avatar),
          const SizedBox(height: 4),
          IconButton(
            onPressed: onLogout,
            tooltip: 'Sair',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
            icon: const Icon(
              Icons.logout_rounded,
              color: AppColors.textSoft,
              size: 18,
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 7, 0, 7),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _humanizeRoleLabel(role),
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  email,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onLogout,
            tooltip: 'Sair',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.logout_rounded,
              color: AppColors.textSoft,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }
}
