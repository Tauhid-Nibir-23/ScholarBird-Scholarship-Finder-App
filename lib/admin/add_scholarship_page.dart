// Thin wrapper around the shared scholarship form so existing admin
// routes keep working. The actual create+edit logic lives in
// `lib/shared/scholarship/scholarship_form_page.dart` so moderators
// can use the same form from their side.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../shared/scholarship/scholarship_form_page.dart';
import 'admin_ui.dart';
import 'widgets/admin_dialogs.dart';

class AddScholarshipPage extends StatelessWidget {
  const AddScholarshipPage({super.key, this.scholarship});

  final DocumentSnapshot<Map<String, dynamic>>? scholarship;

  @override
  Widget build(BuildContext context) => Theme(
        data: AdminTheme.data(context),
        child: ScholarshipFormPage(
          scholarship: scholarship,
          onSaved: (_) {
            AdminDialogs.success(
              context,
              scholarship == null
                  ? 'Scholarship created.'
                  : 'Scholarship updated.',
            );
          },
        ),
      );
}
