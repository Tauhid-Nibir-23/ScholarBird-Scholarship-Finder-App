import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/subscription_model.dart';
import '../../services/subscription_service.dart';
import 'premium_upgrade_screen.dart';

class ManageSubscriptionScreen extends StatelessWidget {
  const ManageSubscriptionScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Manage Subscription')),
      body: StreamBuilder<SubscriptionModel>(
          stream: SubscriptionService().watch(),
          builder: (context, s) {
            if (s.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) {
              return const Center(
                  child: Text('Unable to load membership details.'));
            }
            final x = s.data ?? const SubscriptionModel(status: 'free');
            if (!x.isPremium) {
              return Center(
                  child: ElevatedButton(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const PremiumUpgradeScreen())),
                      child: const Text('Upgrade to Premium')));
            }
            return ListView(padding: const EdgeInsets.all(20), children: [
              _card('Current Plan', x.plan ?? 'Premium'),
              _card('Membership Status', 'Premium Active'),
              _card('Subscription Start Date', _date(x.start)),
              _card('Expiry Date', _date(x.expiry)),
              _card('Remaining Days', '${x.daysRemaining}'),
              _card('Payment Method', x.gateway ?? 'Not available'),
              const SizedBox(height: 16),
              const Text('Membership Benefits',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ...[
                'Unlimited Scholarship Applications',
                'Priority Scholarship Notifications',
                'Advanced Application Tracking',
                'Exclusive Premium Scholarships',
                'Priority Customer Support'
              ].map((v) => ListTile(
                  leading:
                      const Icon(Icons.check_circle, color: Color(0xFF5B7AE8)),
                  title: Text(v))),
              const SizedBox(height: 16),
              const Text('Payment History',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              _PaymentHistorySection(
                uid: FirebaseAuth.instance.currentUser?.uid,
              ),
            ]);
          }));
  Widget _card(String title, String value) =>
      Card(child: ListTile(title: Text(title), trailing: Text(value)));
  String _date(DateTime? d) =>
      d == null ? 'Not available' : '${d.day}/${d.month}/${d.year}';
}

class _PaymentHistorySection extends StatelessWidget {
  const _PaymentHistorySection({required this.uid});

  final String? uid;

  @override
  Widget build(BuildContext context) {
    final userId = uid;
    if (userId == null || userId.isEmpty) {
      return const ListTile(
        leading: Icon(Icons.receipt_long_outlined),
        title: Text('Payment History'),
        subtitle: Text('Sign in to view your payment history.'),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('payments')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const ListTile(
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('Payment History'),
            subtitle: Text('Unable to load payment history right now.'),
          );
        }
        final docs = snapshot.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const ListTile(
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('Payment History'),
            subtitle: Text('No payment history available.'),
          );
        }

        return Column(
          children: docs.map((doc) {
            final data = doc.data();
            final planLabel = (data['planLabel'] ?? data['plan'] ?? 'Pro Plan')
                .toString();
            final amount = data['amount'];
            final currency = (data['currency'] ?? 'BDT').toString();
            final status = (data['status'] ?? 'VALID').toString();
            final rawCreatedAt = data['createdAt'];
            String dateLabel = 'Date unavailable';
            if (rawCreatedAt is Timestamp) {
              final d = rawCreatedAt.toDate();
              dateLabel = '${d.day}/${d.month}/${d.year}';
            }
            final amountText = amount is num && amount > 0
                ? '$currency ${amount.toStringAsFixed(0)}'
                : status;

            return Card(
              child: ListTile(
                leading: const Icon(
                  Icons.receipt_long_outlined,
                  color: Color(0xFF5B7AE8),
                ),
                title: Text(planLabel),
                subtitle: Text('$dateLabel · $status'),
                trailing: Text(
                  amountText,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
