import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import 'payment_checkout_dialog.dart';

/// Paid Application Assistance marketplace for students to request guidance,
/// document prep, SOP review, and full application audits with server-backed
/// payment verification.
class AssistanceRequestsView extends StatefulWidget {
  const AssistanceRequestsView({super.key});

  @override
  State<AssistanceRequestsView> createState() => _AssistanceRequestsViewState();
}

class _AssistanceRequestsViewState extends State<AssistanceRequestsView> {
  AssistanceServiceType _selectedService = AssistanceServiceType.guidance;
  final _scholarshipCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _submitting = false;
  String? _payingRequestId;

  @override
  void dispose() {
    _scholarshipCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    final repo = ScholarBirdScope.of(context).monetizationRepository;
    if (repo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Application assistance service is not configured.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await repo.createAssistanceRequest(
        serviceType: _selectedService,
        scholarshipTitle: _scholarshipCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      _scholarshipCtrl.clear();
      _notesCtrl.clear();
      final gateway = ScholarBirdScope.of(context).paymentGateway;
      if (gateway != null && gateway.isConfigured) {
        await runSslCommerzCheckoutFlow(
          context,
          category: PaidServiceCategory.applicationAssistance,
          referenceId: created.id,
          expectedAmountBdt: created.amountBdt,
          itemTitle: created.serviceType.label,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Assistance request created (Awaiting Payment confirmation).',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create request: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  ScholarBirdTone _statusTone(AssistanceRequestStatus s) {
    return switch (s) {
      AssistanceRequestStatus.completed ||
      AssistanceRequestStatus.paid =>
        ScholarBirdTone.success,
      AssistanceRequestStatus.inReview => ScholarBirdTone.info,
      AssistanceRequestStatus.pendingPayment => ScholarBirdTone.warning,
      AssistanceRequestStatus.cancelled ||
      AssistanceRequestStatus.refunded =>
        ScholarBirdTone.danger,
    };
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;
    final repo = deps.monetizationRepository;

    return Scaffold(
      appBar: AppBar(title: const Text('Application Assistance Services')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SectionHeader(
                title: 'Paid Application Support Packages',
                subtitle:
                    'Request personalized human review from ScholarBird advisors',
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: AssistanceServiceType.values.map((service) {
                  final selected = _selectedService == service;
                  return SizedBox(
                    width: 260,
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: selected
                              ? ScholarBirdColors.primary
                              : ScholarBirdColors.border,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedService = service),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      service.label,
                                      style: AppText.title,
                                    ),
                                  ),
                                  ScholarBirdStatusBadge(
                                    label: '৳${service.priceBdt}',
                                    tone: ScholarBirdTone.info,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(service.description, style: AppText.body),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'New Request · ${_selectedService.label} (৳${_selectedService.priceBdt} BDT)',
                        style: AppText.title,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _scholarshipCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Target Scholarship (optional)',
                          hintText: 'e.g. DAAD EPOS 2027',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Notes for advisor',
                          hintText:
                              'Describe your deadlines or documents needing review…',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Orders start in "Awaiting Payment" until confirmed via server-verified payment gateway validation (`confirmAssistancePayment`).',
                          style: AppText.caption.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        onPressed:
                            _submitting || uid == null ? null : _submitRequest,
                        child: Text(
                          _submitting
                              ? 'Creating request…'
                              : 'Request ${_selectedService.label} (৳${_selectedService.priceBdt})',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (uid != null && repo != null) ...[
                const SizedBox(height: 24),
                const Text('My Assistance Requests', style: AppText.title),
                const SizedBox(height: 10),
                StreamBuilder<List<AssistanceRequest>>(
                  stream: repo.watchUserAssistanceRequests(uid),
                  builder: (_, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const ScholarBirdStateView.loading(
                        message: 'Loading your requests…',
                      );
                    }
                    final items = snap.data ?? const <AssistanceRequest>[];
                    if (items.isEmpty) {
                      return const ScholarBirdStateView.empty(
                        icon: Icons.support_outlined,
                        title: 'No Requests Yet',
                        message:
                            'Submitted application assistance orders will appear here.',
                      );
                    }
                    return Column(
                      children: items
                          .map((r) => Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  title: Text(
                                    r.serviceType.label,
                                    style: AppText.title,
                                  ),
                                  subtitle: Text(
                                    [
                                      if (r.scholarshipTitle.isNotEmpty)
                                        r.scholarshipTitle,
                                      '${r.currency} ${r.amountBdt.toStringAsFixed(0)}',
                                    ].join(' · '),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (r.status ==
                                              AssistanceRequestStatus
                                                  .pendingPayment &&
                                          deps.paymentGateway?.isConfigured ==
                                              true)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: TextButton(
                                            onPressed: _payingRequestId == r.id
                                                ? null
                                                : () async {
                                                    setState(() =>
                                                        _payingRequestId =
                                                            r.id);
                                                    try {
                                                      await runSslCommerzCheckoutFlow(
                                                        context,
                                                        category:
                                                            PaidServiceCategory
                                                                .applicationAssistance,
                                                        referenceId: r.id,
                                                        expectedAmountBdt:
                                                            r.amountBdt,
                                                        itemTitle:
                                                            r.serviceType.label,
                                                      );
                                                    } finally {
                                                      if (mounted) {
                                                        setState(() =>
                                                            _payingRequestId =
                                                                null);
                                                      }
                                                    }
                                                  },
                                            child: Text(
                                              _payingRequestId == r.id
                                                  ? 'Opening…'
                                                  : 'Pay Now',
                                            ),
                                          ),
                                        ),
                                      ScholarBirdStatusBadge(
                                        label: r.status.label,
                                        tone: _statusTone(r.status),
                                      ),
                                    ],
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
      ),
    );
  }
}
