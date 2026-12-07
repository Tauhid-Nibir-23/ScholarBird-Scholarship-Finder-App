import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../scholarship/scholarship_views.dart';
import '../subscription/subscription_views.dart';

/// Shared student landing overview rendered cleanly across mobile, web, and
/// desktop shells.
class StudentHomeView extends StatelessWidget {
  const StudentHomeView({
    super.key,
    required this.onNavigateSection,
  });

  final ValueChanged<String> onNavigateSection;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;
    final sub = SubscriptionScope.of(context);
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
            maxWidth: ScholarBirdBreakpoints.maxContentWidth),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: ScholarBirdColors.primaryDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: ScholarBirdColors.primary,
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const ScholarBirdLogo(size: 32),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Fly Towards Your Future',
                              style:
                                  AppText.display.copyWith(color: Colors.white),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sub.isPremium
                                  ? 'ScholarBird Pro Active · Unlimited AI & Applications'
                                  : 'Discover global scholarships, track deadlines, and prepare stronger applications.',
                              style: AppText.body.copyWith(
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: ScholarBirdColors.primaryDark,
                        ),
                        onPressed: () => onNavigateSection('scholarships'),
                        icon: const Icon(Icons.school_outlined, size: 18),
                        label: const Text('Explore Scholarships'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                        ),
                        onPressed: () => onNavigateSection('ai'),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: const Text('Open AI Advisor'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Featured Opportunities',
              subtitle:
                  'Curated international scholarships open for applications',
              padding: EdgeInsets.zero,
              trailing: TextButton(
                onPressed: () => onNavigateSection('scholarships'),
                child: const Text('See all'),
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<Scholarship>>(
              stream: deps.scholarshipRepository.watchScholarships(),
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const ScholarBirdStateView.loading(
                    message: 'Loading featured scholarships…',
                  );
                }
                final items =
                    (snap.data ?? const <Scholarship>[]).take(6).toList();
                if (items.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No scholarships available yet.'),
                    ),
                  );
                }
                return LayoutBuilder(
                  builder: (_, c) {
                    final cols = ScholarBirdBreakpoints.gridColumns(
                      c.maxWidth,
                      maxColumns: 3,
                    );
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent: 164 * textScale,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, idx) {
                        final s = items[idx];
                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ScholarshipDetailView(scholarship: s),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ScholarBirdStatusBadge(
                                    label: s.country.isEmpty
                                        ? 'Global'
                                        : s.country,
                                    tone: ScholarBirdTone.info,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    s.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.title,
                                  ),
                                  const Spacer(),
                                  Text(
                                    [
                                      if (s.degree.isNotEmpty) s.degree,
                                      if (s.funding.isNotEmpty) s.funding,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.caption,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
            if (uid != null) ...[
              const SizedBox(height: 24),
              SectionHeader(
                title: 'Recent Applications',
                subtitle: 'Track checklist readiness and review updates',
                padding: EdgeInsets.zero,
                trailing: TextButton(
                  onPressed: () => onNavigateSection('applications'),
                  child: const Text('Track all'),
                ),
              ),
              const SizedBox(height: 10),
              StreamBuilder<List<ScholarshipApplication>>(
                stream: deps.applicationRepository.watchUserApplications(uid),
                builder: (_, snap) {
                  final apps = (snap.data ?? const <ScholarshipApplication>[])
                      .take(3)
                      .toList();
                  if (apps.isEmpty) {
                    return const Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.assignment_outlined,
                          color: ScholarBirdColors.primary,
                        ),
                        title: Text('No active applications yet'),
                        subtitle: Text(
                            'Open any scholarship and tap Track Application.'),
                      ),
                    );
                  }
                  return Column(
                    children: apps
                        .map((a) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(a.scholarshipTitle,
                                    style: AppText.title),
                                subtitle: Text(a.country),
                                trailing: ScholarBirdStatusBadge(
                                  label: a.status.label,
                                  tone: ApplicationStatus.isApprovedLike(
                                          a.rawStatus)
                                      ? ScholarBirdTone.success
                                      : ScholarBirdTone.info,
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ApplicationDetailView(
                                      application: a,
                                    ),
                                  ),
                                ),
                              ),
                            ))
                        .toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
