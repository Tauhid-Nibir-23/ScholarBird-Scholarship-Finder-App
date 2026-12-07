/// Thin route wrapper that renders the full `ModeratorDashboard`
/// for any account with the `moderator` role. This used to be a
/// placeholder; the actual panel lives at
/// `lib/moderator/moderator_dashboard.dart`.
library;

import 'package:flutter/material.dart';

import '../../moderator/moderator_dashboard.dart';

/// Root screen shown to a logged-in moderator account.
class ModeratorPanel extends StatelessWidget {
  const ModeratorPanel({super.key});

  @override
  Widget build(BuildContext context) => const ModeratorDashboard();
}
