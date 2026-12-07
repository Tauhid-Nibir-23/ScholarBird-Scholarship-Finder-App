/// Resolves the first route after authentication based on the stored user role.
import 'package:cloud_firestore/cloud_firestore.dart';

import 'user_role.dart';

/// Reads the signed-in user's role and maps it to the correct landing route.
class RoleNavigation {
  const RoleNavigation._();

  /// Returns the route for the authenticated user, defaulting to `/home`.
  ///
  /// Suspended accounts are never routed to admin or moderator surfaces,
  /// even if their stored role is `admin` or `moderator`. Server-side
  /// security rules are unchanged; this is a client-side defense in
  /// depth so a suspended user who opens the app does not land in a
  /// privileged surface.
  static Future<String> routeForUser(String uid) async {
    try {
      final userDocument =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = userDocument.data();
      final suspended = data?['suspended'] == true;
      final role = UserRoleValues.fromValue(data?['role']);
      if (suspended) return '/home';
      switch (role) {
        case UserRole.admin:
          return '/admin';
        case UserRole.moderator:
          return '/moderator';
        case UserRole.student:
        case null:
          return '/home';
      }
    } catch (e) {
      // Do not grant access on an unreadable profile. The caller safely
      // falls back to the normal user landing route.
      // ignore: avoid_print
      print('Unable to resolve user role: $e');
    }

    return '/home';
  }
}
