import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'atenda_logo.dart';

/// Isotipo V2.2 — mesmo asset da marca aprovada.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 32,
    this.color,
    this.frameColor,
  });

  final double size;
  final Color? color;
  final Color? frameColor;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      AtendaLogo.assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticsLabel: 'Atende Ai',
    );
  }
}
