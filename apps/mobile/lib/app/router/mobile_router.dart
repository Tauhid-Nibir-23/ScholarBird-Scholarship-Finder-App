import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../presentation/screens/mobile_shell_screen.dart';

class MobileRouter {
  const MobileRouter._();

  static Widget buildHomeForRole(
    BuildContext context,
    UserRole role,
  ) {
    switch (role) {
      case UserRole.admin:
        return AdminConsoleView(
          onSignedOut: () => Navigator.of(context).pushNamedAndRemoveUntil(
            ScholarBirdRoutes.login,
            (_) => false,
          ),
        );
      case UserRole.moderator:
        return ModeratorWorkspaceView(
          onSignedOut: () => Navigator.of(context).pushNamedAndRemoveUntil(
            ScholarBirdRoutes.login,
            (_) => false,
          ),
        );
      case UserRole.student:
        return const MobileShellScreen();
    }
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case ScholarBirdRoutes.signup:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (ctx) => SignUpView(
            onSignedUp: (navCtx) =>
                Navigator.of(navCtx).pushNamedAndRemoveUntil(
              ScholarBirdRoutes.home,
              (_) => false,
            ),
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
          builder: (_) => const _MobileEntryGate(),
        );
    }
  }
}

class _MobileEntryGate extends StatelessWidget {
  const _MobileEntryGate();

  @override
  Widget build(BuildContext context) {
    return RoleAuthGate(
      studentHomeBuilder: (_) => const MobileShellScreen(),
      onAuthenticated: (ctx, role) {
        final targetRoute = switch (role) {
          UserRole.admin => ScholarBirdRoutes.admin,
          UserRole.moderator => ScholarBirdRoutes.moderator,
          UserRole.student => ScholarBirdRoutes.home,
        };
        Navigator.of(ctx).pushNamedAndRemoveUntil(targetRoute, (_) => false);
      },
      onSignedOut: (ctx) => Navigator.of(ctx).pushNamedAndRemoveUntil(
        ScholarBirdRoutes.login,
        (_) => false,
      ),
    );
  }
}
