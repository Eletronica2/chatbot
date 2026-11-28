import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:admin_panel/screens/dashboard_screen.dart';
import 'package:admin_panel/screens/landing_screen.dart';
import 'package:admin_panel/screens/login_screen.dart';
import 'package:admin_panel/screens/token_action_screen.dart';
import 'package:admin_panel/services/auth_service.dart';
import 'package:admin_panel/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  await authService.restoreSession();
  runApp(const AdminPanelApp());
}

class AdminPanelApp extends StatefulWidget {
  const AdminPanelApp({super.key});

  @override
  State<AdminPanelApp> createState() => _AdminPanelAppState();
}

class _AdminPanelAppState extends State<AdminPanelApp> {
  bool _isAuthenticated = authService.isAuthenticated;
  bool _showLogin = kIsWeb && Uri.base.host.toLowerCase().startsWith('painel.');
  String? _routeOverride;

  bool get _isPanelHost =>
      kIsWeb && Uri.base.host.toLowerCase().startsWith('painel.');

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _bindHashListener();
    }
  }

  void _bindHashListener() {
    Future<void>.delayed(Duration.zero, () async {
      String last = Uri.base.fragment;
      while (mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (!mounted) return;
        final now = Uri.base.fragment;
        if (now != last) {
          last = now;
          if (_routeOverride != null && _routeOverride!.isEmpty && now.isNotEmpty) {
            // Mantém override explícito de "voltar ao login" até o hash ser limpo.
            continue;
          }
          setState(() => _routeOverride = null);
        }
      }
    });
  }

  void _handleLogin() =>
      setState(() => _isAuthenticated = authService.isAuthenticated);

  void _handleLogout() {
    authService.logout();
    setState(() {
      _isAuthenticated = false;
      _showLogin = false;
    });
  }

  void _backToLogin() {
    setState(() {
      _routeOverride = '';
      _showLogin = true;
      _isAuthenticated = authService.isAuthenticated;
    });
  }

  ({String path, String token}) _resolvePublicRoute() {
    final raw = _routeOverride ?? Uri.base.fragment;
    if (raw.trim().isEmpty) {
      return (path: '', token: '');
    }

    final normalized = raw.startsWith('/') ? raw.substring(1) : raw;
    final uri = Uri.tryParse(normalized);
    if (uri == null) {
      return (path: '', token: '');
    }
    return (
      path: uri.path.trim().toLowerCase(),
      token: uri.queryParameters['token']?.trim() ?? '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final publicRoute = _resolvePublicRoute();
    final isTokenPath = publicRoute.path == 'accept-invite' ||
        publicRoute.path == 'reset-password';
    final tokenAction = !_isAuthenticated && isTokenPath
        ? TokenActionScreen(
            mode: publicRoute.path == 'accept-invite'
                ? TokenActionMode.acceptInvite
                : TokenActionMode.resetPassword,
            token: publicRoute.token,
            onBackToLogin: _backToLogin,
          )
        : null;

    final baseTheme = AdminAppTheme.build();

    return MaterialApp(
      title: 'Atende Ai',
      theme: baseTheme,
      darkTheme: baseTheme,
      themeMode: ThemeMode.dark,
      home: tokenAction ??
          (_isAuthenticated
              ? DashboardScreen(onLogout: _handleLogout)
              : (_showLogin
                  ? LoginScreen(
                      onLogin: _handleLogin,
                      onBackToLanding: _isPanelHost
                          ? null
                          : () => setState(() => _showLogin = false),
                    )
                  : LandingScreen(
                      onLoginTap: () => setState(() => _showLogin = true),
                    ))),
    );
  }
}
