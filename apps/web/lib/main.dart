import 'package:flutter/material.dart';

import 'app/config/web_bootstrap.dart';
import 'app/web_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await WebBootstrap.initialize();
  runApp(ScholarBirdWebApp(dependencies: dependencies));
}
