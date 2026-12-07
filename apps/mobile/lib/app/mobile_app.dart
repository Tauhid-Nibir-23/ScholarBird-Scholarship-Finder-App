import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import 'router/mobile_router.dart';

class ScholarBirdMobileApp extends StatefulWidget {
  const ScholarBirdMobileApp({
    super.key,
    required this.dependencies,
  });

  final ScholarBirdDependencies dependencies;

  @override
  State<ScholarBirdMobileApp> createState() => _ScholarBirdMobileAppState();
}

class _ScholarBirdMobileAppState extends State<ScholarBirdMobileApp> {
  late final SubscriptionController _subscriptionController;

  @override
  void initState() {
    super.initState();
    _subscriptionController = SubscriptionController(
      authRepository: widget.dependencies.authRepository,
      subscriptionRepository: widget.dependencies.subscriptionRepository,
    );
  }

  @override
  void dispose() {
    _subscriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScholarBirdScope(
      dependencies: widget.dependencies,
      child: SubscriptionScope(
        controller: _subscriptionController,
        child: MaterialApp(
          title: 'ScholarBird',
          debugShowCheckedModeBanner: false,
          theme: ScholarBirdTheme.light(),
          initialRoute: ScholarBirdRoutes.splash,
          onGenerateRoute: MobileRouter.onGenerateRoute,
        ),
      ),
    );
  }
}
