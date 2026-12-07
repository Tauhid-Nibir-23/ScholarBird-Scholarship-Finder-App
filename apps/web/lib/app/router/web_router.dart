import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../../presentation/screens/web_home_view.dart';
import '../../presentation/screens/web_shell_screen.dart';

/// URL-addressable routing helpers supporting browser back/forward navigation.
class WebRouter {
  const WebRouter._();

  static int tabIndexForRoute(String? routeName) {
    switch (routeName) {
      case ScholarBirdRoutes.scholarships:
        return 1;
      case ScholarBirdRoutes.applications:
        return 2;
      case ScholarBirdRoutes.community:
        return 3;
      case ScholarBirdRoutes.aiAdvisor:
        return 4;
      case ScholarBirdRoutes.mentors:
        return 5;
      case ScholarBirdRoutes.profile:
        return 6;
      case ScholarBirdRoutes.home:
      default:
        return 0;
    }
  }

  static String routeForTabIndex(int index) {
    switch (index) {
      case 1:
        return ScholarBirdRoutes.scholarships;
      case 2:
        return ScholarBirdRoutes.applications;
      case 3:
        return ScholarBirdRoutes.community;
      case 4:
        return ScholarBirdRoutes.aiAdvisor;
      case 5:
        return ScholarBirdRoutes.mentors;
      case 6:
        return ScholarBirdRoutes.profile;
      case 0:
      default:
        return ScholarBirdRoutes.home;
    }
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final name = settings.name ?? ScholarBirdRoutes.splash;
    switch (name) {
      case ScholarBirdRoutes.onboarding:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (ctx) => OnboardingView(
            onFinished: () => Navigator.of(ctx).pushNamedAndRemoveUntil(
              ScholarBirdRoutes.login,
              (_) => false,
            ),
          ),
        );
      case ScholarBirdRoutes.signup:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (ctx) => SignUpView(
            onSignedUp: (navCtx) => Navigator.of(navCtx)
                .pushNamedAndRemoveUntil(ScholarBirdRoutes.home, (_) => false),
          ),
        );
      case ScholarBirdRoutes.admin:
      case ScholarBirdRoutes.moderator:
      case ScholarBirdRoutes.home:
      case ScholarBirdRoutes.scholarships:
      case ScholarBirdRoutes.applications:
      case ScholarBirdRoutes.community:
      case ScholarBirdRoutes.aiAdvisor:
      case ScholarBirdRoutes.mentors:
      case ScholarBirdRoutes.profile:
      case ScholarBirdRoutes.saved:
      case ScholarBirdRoutes.subscription:
      case ScholarBirdRoutes.resources:
      case ScholarBirdRoutes.journey:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _WebAuthGate(requestedRoute: name),
        );
      case ScholarBirdRoutes.login:
      case ScholarBirdRoutes.splash:
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) =>
              const _WebAuthGate(requestedRoute: ScholarBirdRoutes.home),
        );
    }
  }
}

class _WebAuthGate extends StatelessWidget {
  const _WebAuthGate({required this.requestedRoute});
  final String requestedRoute;

  Widget _buildStudentDestination() {
    switch (requestedRoute) {
      case ScholarBirdRoutes.saved:
        return Scaffold(
          backgroundColor: WebAppVisuals.background,
          appBar: AppBar(title: const Text('Saved Scholarships')),
          body: ScholarshipDiscoveryView(
            initialSavedOnly: true,
            showFundingAndSortControls: true,
            cardBuilder: (_, s, isSaved, selected, onTap, onToggleSave) =>
                WebAppScholarshipCard(
              scholarship: s,
              isSaved: isSaved,
              selected: selected,
              onTap: onTap,
              onToggleSave: onToggleSave,
            ),
          ),
        );
      case ScholarBirdRoutes.subscription:
        return const ManageSubscriptionView();
      case ScholarBirdRoutes.resources:
        return const ReferenceResourcesView();
      case ScholarBirdRoutes.journey:
        return const JourneyListView();
      default:
        return WebShellScreen(
          initialTab: WebRouter.tabIndexForRoute(requestedRoute),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RoleAuthGate(
      studentHomeBuilder: (_) => _buildStudentDestination(),
      onAuthenticated: (ctx, role) {
        final next = switch (role) {
          UserRole.admin => ScholarBirdRoutes.admin,
          UserRole.moderator => ScholarBirdRoutes.moderator,
          UserRole.student => requestedRoute == ScholarBirdRoutes.login ||
                  requestedRoute == ScholarBirdRoutes.splash
              ? ScholarBirdRoutes.home
              : requestedRoute,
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
