import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_presentation/scholarbird_presentation.dart';

import '../presentation/screens/web_scholarship_camera.dart';
import 'router/web_router.dart';

class ScholarBirdWebApp extends StatefulWidget {
  const ScholarBirdWebApp({
    super.key,
    required this.dependencies,
  });

  final ScholarBirdDependencies dependencies;

  @override
  State<ScholarBirdWebApp> createState() => _ScholarBirdWebAppState();
}

class _ScholarBirdWebAppState extends State<ScholarBirdWebApp> {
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
        child: ScholarshipMediaCaptureScope(
          captureFromCamera: captureWebScholarshipFromCamera,
          pickFromGallery: pickWebScholarshipImage,
          child: MaterialApp(
            title: 'ScholarBird',
            debugShowCheckedModeBanner: false,
            theme: ScholarBirdTheme.light(),
            initialRoute: ScholarBirdRoutes.home,
            onGenerateRoute: WebRouter.onGenerateRoute,
          ),
        ),
      ),
    );
  }
}
