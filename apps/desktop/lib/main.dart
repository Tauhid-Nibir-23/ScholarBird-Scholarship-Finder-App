import 'package:flutter/material.dart';

import 'app/config/desktop_bootstrap.dart';
import 'app/desktop_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await DesktopBootstrap.initialize();
  runApp(ScholarBirdDesktopApp(dependencies: dependencies));
}
