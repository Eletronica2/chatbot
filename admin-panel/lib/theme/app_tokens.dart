import 'package:flutter/material.dart';

/// Atende Ai — Design System V3 (tokens do protótipo V2.2 aprovado).
/// Hex só neste arquivo; features consomem tokens semânticos.
class AppColors {
  static const Color background = Color(0xFF0B1113);
  static const Color backgroundElevated = Color(0xFF101719);
  static const Color sidebar = Color(0xFF101719);
  static const Color surface = Color(0xFF141D20);
  static const Color surfaceElevated = Color(0xFF1A2527);
  static const Color surfaceHover = Color(0xFF203032);
  static const Color surfaceAlt = surfaceElevated;
  static const Color surfaceSoft = surfaceHover;
  static const Color glass = Color(0xCC141D20);
  static const Color workspace = Color(0xFF192426);
  static const Color border = Color(0xFF293A38);
  static const Color borderInteractive = Color(0xFF3A6051);
  static const Color borderSubtle = Color(0xFF223330);
  static const Color divider = Color(0xFF293A38);
  static const Color text = Color(0xFFF0F5F2);
  static const Color textPrimary = text;
  static const Color textSecondary = Color(0xFFA1B5B0);
  static const Color textTertiary = Color(0xFF829792);
  static const Color textMuted = textSecondary;
  static const Color textSoft = textTertiary;

  static const Color primary = Color(0xFF49F2B5);
  static const Color primaryHover = Color(0xFF87FFD1);
  static const Color primaryStrong = Color(0xFF08BFA6);
  static const Color primarySoft = primaryHover;
  static const Color primaryMuted = Color(0x2649F2B5);
  static const Color onPrimary = Color(0xFF0B2118);

  static const Color accent = Color(0xFF08BFA6);
  static const Color accentSecondary = accent;
  static const Color accentCyan = primary;
  static const Color accentBlue = Color(0xFF8EBFFF);
  static const Color accentBlueMuted = Color(0x268EBFFF);
  static const Color accentBlueDeep = Color(0xFF5B9BE0);
  static const Color accentPurple = accent;
  static const Color accentPurpleDeep = Color(0xFF08786C);
  static const Color borderHighlight = Color(0x3349F2B5);

  static const Color success = Color(0xFF8AFAD0);
  static const Color successSurface = Color(0xFF12392C);
  static const Color warning = Color(0xFFF4C975);
  static const Color warningSurface = Color(0xFF392E1E);
  static const Color danger = Color(0xFFFF8489);
  static const Color error = danger;
  static const Color errorSurface = Color(0xFF39242A);
  static const Color info = Color(0xFF8EBFFF);
  static const Color infoSurface = Color(0xFF1B303F);
  static const Color neutralSurface = Color(0xFF202C2E);

  static const Color navHover = Color(0xFF1C292A);
  static const Color navActive = Color(0xFF1D392F);
  static const Color topbar = Color(0xED0E1618);

  static const Color whatsappBubble = Color(0xFF263B34);
  static const Color whatsappReply = Color(0xFF1C5A42);
  static const Color whatsappPattern = Color(0xFF101E1A);
}

class AppGradients {
  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF86FFBF), Color(0xFF08BFA6)],
  );

  static const LinearGradient brandFold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF47F7C5), Color(0xFF08786C)],
  );

  static const LinearGradient progress = LinearGradient(
    colors: [Color(0xFF08BFA6), Color(0xFF49F2B5)],
  );

  static const LinearGradient page = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E1618), Color(0xFF0B1113), Color(0xFF0A1214)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient meshTop = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [
      Color(0x1849F2B5),
      Colors.transparent,
      Color(0x1208BFA6),
    ],
  );

  static const LinearGradient glassPanel = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.surfaceElevated, AppColors.surface],
  );

  static const LinearGradient accent = progress;
  static const LinearGradient brandIcon = brand;
  static const LinearGradient heroBackdrop = page;
  static const LinearGradient violetGlow = brandFold;
  static const LinearGradient primaryCta = brand;
  static const LinearGradient premiumOrange = primaryCta;
}

class AppBreakpoints {
  static const double mobile = 650;
  static const double smallTablet = 680;
  static const double drawer = 920;
  static const double compactGrid = 1100;
  static const double notebook = 1250;
  static const double desktop = 1440;

  /// Compat: layout compacto (mobile/tablet estreito).
  static const double compact = mobile;

  /// Compat: grid médio.
  static const double medium = compactGrid;

  /// Compat: desktop largo.
  static const double wide = desktop;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;

  static bool usePersistentSidebar(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= drawer;

  static bool useInboxSplit(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= compactGrid;

  static bool isNotebook(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= drawer && w < notebook;
  }
}

class AppLayout {
  static const double sidebarExpanded = 244;
  static const double sidebarExpandedNotebook = 224;
  static const double sidebarCollapsed = 76;
  static const double sidebarDrawer = 258;
  static const double topbarDesktop = 71;
  static const double topbarTablet = 64;
  static const double topbarMobile = 59;
  static const double inputMinHeight = 42;
  static const double actionMinHeight = 42;
  static const double iconDefault = 20;
  static const double iconNavigation = 19;
  static const double iconMetric = 18;
  static const double dialogStandard = 600;
  static const double dialogWide = 910;
  static const double inboxWidth = 310;
  static const double inboxListMin = 260;
  static const double contextPanelWidth = 240;
  static const double contextPanelMinViewport = 1250;
  static const double contextPanelMinDetailWidth = 640;
  static const double phonePreviewWidth = 284;

  static double sidebarWidth(BuildContext context, {required bool collapsed}) {
    if (collapsed) return sidebarCollapsed;
    final w = MediaQuery.sizeOf(context).width;
    if (w < AppBreakpoints.notebook) return sidebarExpandedNotebook;
    return sidebarExpanded;
  }
}

class AppPageInsets {
  static EdgeInsets of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < AppBreakpoints.mobile) {
      return const EdgeInsets.fromLTRB(16, 16, 16, 16);
    }
    if (width < AppBreakpoints.drawer) {
      return const EdgeInsets.fromLTRB(18, 18, 18, 18);
    }
    if (width < AppBreakpoints.notebook) {
      return const EdgeInsets.fromLTRB(24, 24, 24, 24);
    }
    return const EdgeInsets.fromLTRB(28, 28, 28, 28);
  }
}

class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double content = 20;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;
  static const double section = 48;
  static const double block = 64;
}

class AppRadius {
  static const BorderRadius sm = BorderRadius.all(Radius.circular(8));
  static const BorderRadius md = BorderRadius.all(Radius.circular(10));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(12));
  static const BorderRadius xl = BorderRadius.all(Radius.circular(16));
  static const BorderRadius xxl = BorderRadius.all(Radius.circular(21));
  static const BorderRadius xxxl = BorderRadius.all(Radius.circular(22));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(100));

  static const double field = 10;
  static const double button = 10;
  static const double card = 16;
  static const double dialog = 21;
  static const double hero = 22;
}

class AppDurations {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 300);
  static const Duration menu = Duration(milliseconds: 160);
  static const Duration dialog = Duration(milliseconds: 200);
}

class AppShadows {
  static const List<BoxShadow> surface = <BoxShadow>[
    BoxShadow(
      color: Color(0x12000000),
      blurRadius: 12,
      offset: Offset(0, 3),
    ),
  ];

  static const List<BoxShadow> overlay = <BoxShadow>[
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 40,
      offset: Offset(0, 14),
    ),
  ];

  static const List<BoxShadow> dialog = <BoxShadow>[
    BoxShadow(
      color: Color(0x99000000),
      blurRadius: 100,
      offset: Offset(0, 30),
    ),
  ];

  static const List<BoxShadow> primaryCta = <BoxShadow>[
    BoxShadow(
      color: Color(0x1449F2B5),
      blurRadius: 18,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> panelHover = <BoxShadow>[];
  static const List<BoxShadow> card = surface;
  static const List<BoxShadow> hover = overlay;

  static const List<BoxShadow> glowCyan = <BoxShadow>[
    BoxShadow(color: Color(0x2249F2B5), blurRadius: 16),
  ];
  static const List<BoxShadow> glowOrange = glowCyan;
  static const List<BoxShadow> glowBlue = <BoxShadow>[
    BoxShadow(color: Color(0x228EBFFF), blurRadius: 18),
  ];
  static const List<BoxShadow> navActive = <BoxShadow>[
    BoxShadow(
      color: Color(0x1849F2B5),
      blurRadius: 12,
      offset: Offset(0, 2),
    ),
  ];
  static const List<BoxShadow> glowViolet = glowCyan;
  static const List<BoxShadow> cinematic = dialog;
}

class AppStatusColors {
  static Color foreground(String kind) {
    switch (kind) {
      case 'success':
        return AppColors.success;
      case 'warning':
        return AppColors.warning;
      case 'error':
        return AppColors.danger;
      case 'info':
        return AppColors.info;
      default:
        return AppColors.textSecondary;
    }
  }

  static Color surface(String kind) {
    switch (kind) {
      case 'success':
        return AppColors.successSurface;
      case 'warning':
        return AppColors.warningSurface;
      case 'error':
        return AppColors.errorSurface;
      case 'info':
        return AppColors.infoSurface;
      default:
        return AppColors.neutralSurface;
    }
  }
}
