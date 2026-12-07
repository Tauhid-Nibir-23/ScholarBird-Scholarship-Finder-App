import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../mappers/firestore_mappers.dart';

class FirebaseSubscriptionRepository implements SubscriptionRepository {
  FirebaseSubscriptionRepository({
    required FunctionsGateway functionsGateway,
    FirebaseFirestore? firestore,
  })  : _functionsGateway = functionsGateway,
        _firestore = firestore;

  final FunctionsGateway _functionsGateway;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<SubscriptionInfo> watchSubscription(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .snapshots()
        .map((doc) => FirestoreMappers.subscriptionFromMap(doc.data()));
  }

  @override
  Future<SubscriptionInfo> activatePlan(
    SubscriptionPlanId plan, {
    double? amount,
    String currency = 'BDT',
  }) async {
    final res = await _functionsGateway.call(
      'grantPremiumDemo',
      parameters: <String, dynamic>{
        'plan': plan.id,
        'amount': amount ?? plan.priceBdt,
        'currency': currency,
      },
    );
    return SubscriptionInfo(
      status: 'premium',
      plan: res['plan']?.toString() ?? plan.id,
      expiry: DateTime.tryParse(res['expiry']?.toString() ?? ''),
      gateway: 'demo',
      transactionId: res['transactionId']?.toString(),
    );
  }

  @override
  Future<SubscriptionInfo> cancelSubscription() async {
    await _functionsGateway.call('cancelSubscription');
    return const SubscriptionInfo(status: 'free');
  }

  @override
  Stream<List<PaymentRecord>> watchPaymentHistory(String uid) {
    return _db
        .collection(kCollectionUsers)
        .doc(uid)
        .collection('payments')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((doc) {
              final data = doc.data();
              return PaymentRecord(
                transactionId: (data['transactionId'] ?? doc.id).toString(),
                plan: (data['plan'] ?? '').toString(),
                planLabel: (data['planLabel'] ?? data['plan'] ?? 'Pro Plan')
                    .toString(),
                amount: FirestoreMappers.asDouble(data['amount']),
                currency: (data['currency'] ?? 'BDT').toString(),
                status: (data['status'] ?? 'VALID').toString(),
                provider: (data['provider'] ?? 'demo').toString(),
                createdAt: FirestoreMappers.parseDate(data['createdAt']),
              );
            }).toList());
  }
}
