import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/commercial_contact.dart';
import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';
import '../widgets/atenda_logo.dart';
import '../widgets/public_surface.dart';
import 'signup_dialog.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({
    super.key,
    required this.onLoginTap,
    this.onSignupTap,
  });

  final VoidCallback onLoginTap;
  final VoidCallback? onSignupTap;

  void _openSignup(BuildContext context) {
    if (onSignupTap != null) {
      onSignupTap!();
      return;
    }
    showAppDialog(
      context: context,
      builder: (_) => const SignupDialog(),
    );
  }

  Future<void> _openCommercialWhatsApp(BuildContext context) async {
    if (!isCommercialWhatsAppConfigured) {
      _openSignup(context);
      return;
    }
    final uri = commercialWhatsAppUri(
      prefilledMessage: 'Olá! Quero saber mais sobre o Atende Ai.',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o WhatsApp.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < AppBreakpoints.drawer;
    final contentWidth = _landingContentWidth(width);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const Positioned.fill(child: PublicAtmosphere(vivid: true)),
          SafeArea(
            child: Column(
              children: [
                _PublicNav(
                  compact: compact,
                  contentWidth: contentWidth,
                  onLogin: onLoginTap,
                  onStart: () => _openSignup(context),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            compact ? 16 : 40,
                            compact ? 28 : 70,
                            compact ? 16 : 40,
                            0,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: contentWidth),
                              child: compact
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _HeroCopy(
                                          onStart: () => _openSignup(context),
                                          onLogin: onLoginTap,
                                          onWhatsApp:
                                              isCommercialWhatsAppConfigured
                                                  ? () =>
                                                      _openCommercialWhatsApp(
                                                        context,
                                                      )
                                                  : null,
                                        ),
                                        const SizedBox(height: 36),
                                        const _MiniDashboardPreview(),
                                      ],
                                    )
                                  : Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          flex: 10,
                                          child: _HeroCopy(
                                            onStart: () => _openSignup(context),
                                            onLogin: onLoginTap,
                                            onWhatsApp:
                                                isCommercialWhatsAppConfigured
                                                    ? () =>
                                                        _openCommercialWhatsApp(
                                                          context,
                                                        )
                                                    : null,
                                          ),
                                        ),
                                        SizedBox(width: width < 1600 ? 36 : 64),
                                        const Expanded(
                                          flex: 11,
                                          child: _MiniDashboardPreview(),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 56),
                        _FeaturesSection(contentWidth: contentWidth),
                        _LandingFooter(contentWidth: contentWidth),
                      ],
                    ),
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

double _landingContentWidth(double viewportWidth) {
  if (viewportWidth < 700) return 1320;
  return (viewportWidth * 0.90).clamp(0, 2820).toDouble();
}

class _PublicNav extends StatelessWidget {
  const _PublicNav({
    required this.compact,
    required this.contentWidth,
    required this.onLogin,
    required this.onStart,
  });

  final bool compact;
  final double contentWidth;
  final VoidCallback onLogin;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 40, 24, compact ? 16 : 40, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentWidth),
          child: Row(
            children: [
              const AtendaLogo(height: 36),
              const Spacer(),
              if (!compact) ...[
                TextButton(
                  onPressed: onLogin,
                  child: Text(
                    'Entrar',
                    style: GoogleFonts.inter(
                      color: const Color(0xFFC5D5CF),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              PublicPrimaryButton(
                label: compact ? 'Começar' : 'Conhecer a plataforma',
                icon: Icons.chevron_right_rounded,
                onTap: onStart,
                height: 42,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy({
    required this.onStart,
    required this.onLogin,
    this.onWhatsApp,
  });

  final VoidCallback onStart;
  final VoidCallback onLogin;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final titleSize = width < 650
        ? 43.0
        : (width < 1100 ? 52.0 : 72.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.successSurface,
            borderRadius: AppRadius.pill,
            border: Border.all(color: const Color(0x4D3F7563)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'Atendimento inteligente no WhatsApp',
                style: GoogleFonts.inter(
                  color: AppColors.success,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Seu cliente chama.\n',
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: titleSize,
                  height: 1.03,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -3.4,
                ),
              ),
              TextSpan(
                text: 'A gente atende.',
                style: GoogleFonts.inter(
                  color: AppColors.primary,
                  fontSize: titleSize,
                  height: 1.03,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -3.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Text(
            'Conecte sua equipe, conversas e automações em uma única plataforma inteligente. Um atendimento mais organizado, próximo e preparado para crescer.',
            style: GoogleFonts.inter(
              color: const Color(0xFFB2C7BE),
              fontSize: 17,
              height: 1.7,
            ),
          ),
        ),
        const SizedBox(height: 28),
        LayoutBuilder(
          builder: (context, constraints) {
            final stack = constraints.maxWidth < 420;
            final buttons = <Widget>[
              PublicPrimaryButton(
                label: 'Conhecer a plataforma',
                icon: Icons.chevron_right_rounded,
                onTap: onStart,
                height: 48,
              ),
              PublicSecondaryButton(
                label: 'Entrar como cliente',
                onTap: onLogin,
              ),
              if (onWhatsApp != null)
                PublicSecondaryButton(
                  label: 'Falar no WhatsApp',
                  onTap: onWhatsApp,
                ),
            ];
            if (stack) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    buttons[i],
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: buttons,
            );
          },
        ),
        const SizedBox(height: 21),
        Row(
          children: [
            const Icon(Icons.verified_user_outlined,
                size: 16, color: Color(0xFFADCBC0)),
            const SizedBox(width: 8),
            Text(
              'Acesso seguro · WhatsApp integrado',
              style: GoogleFonts.inter(
                color: const Color(0xFFADCBC0),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniDashboardPreview extends StatefulWidget {
  const _MiniDashboardPreview();

  @override
  State<_MiniDashboardPreview> createState() => _MiniDashboardPreviewState();
}

class _MiniDashboardPreviewState extends State<_MiniDashboardPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _float;

  @override
  void initState() {
    super.initState();
    _float = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 720;
    // Altura explícita também no mobile: dentro de ScrollView, Expanded/null
    // colapsava o preview e gerava captura/tela “vazia” em 390×844.
    final height = narrow ? 520.0 : 470.0;
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final dy = (_float.value - 0.5) * 8;
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: child!),
              if (!narrow) ...[
                Positioned(
                  right: -6,
                  top: 28 + dy,
                  child: const _FloatCard(
                    icon: Icons.auto_awesome_rounded,
                    title: 'IA presente no atendimento',
                    subtitle: 'Automação integrada',
                  ),
                ),
                Positioned(
                  left: 0,
                  bottom: 18 - dy,
                  child: const _FloatCard(
                    icon: Icons.done_all_rounded,
                    title: 'Mensagem entregue',
                    subtitle: 'Acompanhe seus resultados',
                  ),
                ),
              ],
            ],
          ),
        );
      },
      child: Container(
        height: height,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.overlay,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AtendaLogo(height: 28),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.successSurface,
                    borderRadius: AppRadius.pill,
                    border: Border.all(color: const Color(0x4D3F7563)),
                  ),
                  child: Text(
                    'Conectado',
                    style: GoogleFonts.inter(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: narrow
                  ? const Column(
                      children: [
                        Expanded(child: _MiniContactList()),
                        SizedBox(height: 10),
                        Expanded(child: _MiniChatDemo()),
                      ],
                    )
                  : const Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 148,
                          child: _MiniContactList(),
                        ),
                        SizedBox(width: 10),
                        Expanded(child: _MiniChatDemo()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatCard extends StatelessWidget {
  const _FloatCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF203B32),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFF4B7967)),
        boxShadow: const [
          BoxShadow(color: Color(0x70000000), blurRadius: 22, offset: Offset(0, 10)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.primary, size: 18),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniContactList extends StatelessWidget {
  const _MiniContactList();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.sidebar,
        borderRadius: AppRadius.xl,
        border: Border.all(color: AppColors.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Conversas'),
          SizedBox(height: 8),
          _PreviewRow(
            initials: 'MR',
            title: 'Mariana Ribeiro',
            excerpt: 'Gostaria de confirmar meu pedido.',
          ),
          _PreviewRow(
            initials: '27',
            title: 'Cliente 27',
            excerpt: 'Obrigado pelo atendimento!',
          ),
          _PreviewRow(
            initials: '08',
            title: 'Cliente 08',
            excerpt: 'Qual o horário de funcionamento?',
          ),
        ],
      ),
    );
  }
}

class _MiniChatDemo extends StatelessWidget {
  const _MiniChatDemo();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF172627),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF365049)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Mariana Ribeiro',
                  style: GoogleFonts.inter(
                    color: AppColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.infoSurface,
                  borderRadius: AppRadius.pill,
                ),
                child: Text(
                  'IA',
                  style: GoogleFonts.inter(
                    color: AppColors.info,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _ChatBubble(
            text: 'Olá! Gostaria de confirmar meu pedido.',
            outgoing: false,
          ),
          const SizedBox(height: 6),
          const _ChatBubble(
            text: 'Olá, Mariana! Vou verificar seu pedido para você.',
            outgoing: true,
          ),
          const SizedBox(height: 6),
          const _ChatBubble(text: 'Obrigada!', outgoing: false),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.text, required this.outgoing});

  final String text;
  final bool outgoing;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: outgoing ? const Color(0xFF1F4A3C) : const Color(0xFF1A2A2C),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: outgoing ? const Color(0xFF3F7563) : AppColors.border,
          ),
        ),
        child: Text(
          text,
          style: GoogleFonts.inter(
            color: AppColors.text,
            fontSize: 12,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.inter(
        color: AppColors.textMuted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _FeaturesSection extends StatelessWidget {
  const _FeaturesSection({required this.contentWidth});

  final double contentWidth;

  static const _items = <(IconData, String, String)>[
    (
      Icons.chat_bubble_rounded,
      'Atenda em um só lugar',
      'Organize a fila, distribua conversas e acompanhe sua equipe.',
    ),
    (
      Icons.auto_awesome_rounded,
      'Automatize com inteligência',
      'Crie fluxos e respostas para atender com mais agilidade.',
    ),
    (
      Icons.campaign_rounded,
      'Mantenha contato',
      'Gerencie templates, campanhas e acompanhe suas entregas.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < AppBreakpoints.drawer;
    final cols = width < 900 ? 1 : 3;

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 40, 8, compact ? 16 : 40, 48),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Uma plataforma, múltiplas possibilidades',
                style: GoogleFonts.inter(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Tecnologia que aproxima pessoas.',
                style: GoogleFonts.inter(
                  color: AppColors.text,
                  fontSize: compact ? 28 : 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.2,
                ),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(
                builder: (context, constraints) {
                  final gap = 15.0;
                  final cardW = cols == 1
                      ? constraints.maxWidth
                      : (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final item in _items)
                        SizedBox(
                          width: cardW,
                          child: _FeatureCard(
                            icon: item.$1,
                            title: item.$2,
                            body: item.$3,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(height: 14),
          Text(
            title,
            style: GoogleFonts.inter(
              color: AppColors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: GoogleFonts.inter(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _LandingFooter extends StatelessWidget {
  const _LandingFooter({required this.contentWidth});

  final double contentWidth;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.drawer;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 40,
        22,
        compact ? 16 : 40,
        28,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentWidth),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Text(
                'Atende Ai · Atendimento inteligente no WhatsApp',
                style: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
              Text(
                '© ${DateTime.now().year} Atende Ai. Todos os direitos reservados.',
                style: GoogleFonts.inter(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.initials,
    required this.title,
    required this.excerpt,
  });

  final String initials;
  final String title;
  final String excerpt;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.infoSurface,
              borderRadius: AppRadius.sm,
            ),
            child: Text(
              initials,
              style: GoogleFonts.inter(
                color: AppColors.info,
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
                  title,
                  style: GoogleFonts.inter(
                    color: AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  excerpt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 12,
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
