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
                  onLogin: onLoginTap,
                  onStart: () => _openSignup(context),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 16 : 40,
                      compact ? 28 : 70,
                      compact ? 16 : 40,
                      48,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1320),
                        child: compact
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _HeroCopy(
                                    onStart: () => _openSignup(context),
                                    onLogin: onLoginTap,
                                    onWhatsApp: isCommercialWhatsAppConfigured
                                        ? () => _openCommercialWhatsApp(context)
                                        : null,
                                  ),
                                  const SizedBox(height: 36),
                                  const _MiniDashboardPreview(),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: _HeroCopy(
                                      onStart: () => _openSignup(context),
                                      onLogin: onLoginTap,
                                      onWhatsApp:
                                          isCommercialWhatsAppConfigured
                                              ? () => _openCommercialWhatsApp(
                                                    context,
                                                  )
                                              : null,
                                    ),
                                  ),
                                  const SizedBox(width: 45),
                                  const Expanded(
                                    child: _MiniDashboardPreview(),
                                  ),
                                ],
                              ),
                      ),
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

class _PublicNav extends StatelessWidget {
  const _PublicNav({
    required this.compact,
    required this.onLogin,
    required this.onStart,
  });

  final bool compact;
  final VoidCallback onLogin;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 40, 24, compact ? 16 : 40, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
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

class _MiniDashboardPreview extends StatelessWidget {
  const _MiniDashboardPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 450),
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
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.sidebar,
              borderRadius: AppRadius.xl,
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Conversas',
                  style: GoogleFonts.inter(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                const _PreviewRow(
                  initials: '14',
                  title: 'Cliente 14',
                  excerpt: 'Gostaria de confirmar meu pedido.',
                ),
                const _PreviewRow(
                  initials: '27',
                  title: 'Cliente 27',
                  excerpt: 'Obrigado pelo atendimento!',
                ),
                const _PreviewRow(
                  initials: '08',
                  title: 'Cliente 08',
                  excerpt: 'Qual o horário de funcionamento?',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF182725), Color(0xFF12201E)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF36584D)),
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
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Olá, equipe.',
                        style: GoogleFonts.inter(
                          color: AppColors.text,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Fila, automações e WhatsApp em um só lugar.',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFC0D3CB),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const AtendaLogo(height: 56, showWordmark: false),
              ],
            ),
          ),
        ],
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
