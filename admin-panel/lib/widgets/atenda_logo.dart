import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_tokens.dart';

/// Marca V2.2 (assets/brand/atende-ai-mark-v3.svg) + wordmark.
class AtendaLogo extends StatelessWidget {
  const AtendaLogo({
    super.key,
    this.height = 32,
    this.showWordmark = true,
    this.color = AppColors.primary,
    this.wordmarkColor = AppColors.text,
  });

  final double height;
  final bool showWordmark;
  final Color color;
  final Color wordmarkColor;

  static const String assetPath = 'assets/brand/atende-ai-mark-v3.svg';

  @override
  Widget build(BuildContext context) {
    final markSize = height;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          assetPath,
          width: markSize,
          height: markSize,
          fit: BoxFit.contain,
          semanticsLabel: 'Atende Ai',
        ),
        if (showWordmark) ...[
          SizedBox(width: height * 0.28),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Atende',
                  style: GoogleFonts.inter(
                    color: wordmarkColor,
                    fontSize: height * 0.52,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.9,
                    height: 1,
                  ),
                ),
                TextSpan(
                  text: ' Ai',
                  style: GoogleFonts.inter(
                    color: color,
                    fontSize: height * 0.52,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.9,
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
