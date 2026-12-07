import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../presentation/screens/desktop_shell_screen.dart';

class DesktopRouter {
  const DesktopRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case ScholarBirdRoutes.signup:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (ctx) => SignUpView(
            onSignedUp: (navCtx) => Navigator.of(navCtx)
                .pushNamedAndRemoveUntil(ScholarBirdRoutes.home, (_) => false),
          ),
        );
      case ScholarBirdRoutes.home:
      case ScholarBirdRoutes.admin:
      case ScholarBirdRoutes.moderator:
      case ScholarBirdRoutes.login:
      case ScholarBirdRoutes.splash:
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const _DesktopEntryGate(),
        );
    }
  }
}

class _DesktopEntryGate extends StatelessWidget {
  const _DesktopEntryGate();

  @override
  Widget build(BuildContext context) {
    return RoleAuthGate(
      studentHomeBuilder: (_) => const DesktopShellScreen(),
      onAuthenticated: (ctx, role) {
        final next = switch (role) {
          UserRole.admin => ScholarBirdRoutes.admin,
          UserRole.moderator => ScholarBirdRoutes.moderator,
          UserRole.student => ScholarBirdRoutes.home,
        };
        Navigator.of(ctx).pushNamedAndRemoveUntil(next, (_) => false);
      },
      onSignedOut: (ctx) => Navigator.of(ctx).pushNamedAndRemoveUntil(
        ScholarBirdRoutes.login,
        (_) => false,
      ),
    );
  }
}
