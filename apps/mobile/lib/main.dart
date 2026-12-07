import 'package:flutter/material.dart';

import 'app/config/mobile_bootstrap.dart';
import 'app/mobile_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await MobileBootstrap.initialize();
  runApp(ScholarBirdMobileApp(dependencies: dependencies));
}
