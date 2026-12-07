import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../mappers/firestore_mappers.dart';

/// Server-backed SSLCommerz gateway adapter routed strictly through Firebase
/// Cloud Functions. Never validates payments or activates entitlements on the client.
class ServerSslCommerzPaymentGateway implements PaymentGatewayProvider {
  ServerSslCommerzPaymentGateway({
    required FunctionsGateway functionsGateway,
  }) : _functionsGateway = functionsGateway;

  final FunctionsGateway _functionsGateway;

  @override
  String get providerId => 'sslcommerz';

  @override
  bool get isConfigured => true;

  @override
  Future<PaymentCheckoutSession> createCheckout({
    required PaidServiceCategory category,
    required String referenceId,
    required double expectedAmountBdt,
    String? idempotencyKey,
  }) async {
    final res = await _functionsGateway.call(
      'createPaymentSession',
      parameters: <String, dynamic>{
        'category': category.id,
        'referenceId': referenceId,
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'idempotencyKey': idempotencyKey,
      },
    );
    final checkoutUrl = res['checkoutUrl']?.toString() ?? '';
    return PaymentCheckoutSession(
      providerId: providerId,
      transactionId: (res['transactionId'] ?? '').toString(),
      amount: FirestoreMappers.asDouble(res['amount'], expectedAmountBdt),
      currency: (res['currency'] ?? 'BDT').toString(),
      configured: checkoutUrl.isNotEmpty,
      checkoutUrl: checkoutUrl.isEmpty ? null : checkoutUrl,
      sessionKey: (res['sessionKey'] ?? '').toString(),
      status: (res['status'] ?? 'processing').toString(),
      isSandbox: res['isSandbox'] != false,
      statusMessage: checkoutUrl.isEmpty
          ? 'SSLCommerz checkout URL was not returned by server.'
          : 'Redirecting to SSLCommerz gateway...',
    );
  }

  @override
  Future<PaymentVerificationResult> verifyPayment({
    required String transactionId,
    required String validationToken,
    required String referenceId,
  }) async {
    if (validationToken.trim().isEmpty) {
      return checkTransactionStatus(transactionId: transactionId);
    }
    final res = await _functionsGateway.call(
      'verifySslCommerzPayment',
      parameters: <String, dynamic>{
        'plan': referenceId,
        'tranId': transactionId,
        'valId': validationToken,
      },
    );
    return PaymentVerificationResult(
      verified: res['status']?.toString().toUpperCase() == 'PREMIUM',
      providerId: providerId,
      transactionId: res['transactionId']?.toString() ?? transactionId,
      amount: FirestoreMappers.asDouble(res['amount']),
      currency: (res['currency'] ?? 'BDT').toString(),
      status: res['status']?.toString() ?? 'UNKNOWN',
      referenceId: referenceId,
    );
  }

  @override
  Future<PaymentVerificationResult> checkTransactionStatus({
    required String transactionId,
  }) async {
    final res = await _functionsGateway.call(
      'getPaymentTransactionStatus',
      parameters: <String, dynamic>{'transactionId': transactionId},
    );
    final status = (res['status'] ?? 'pending').toString().toLowerCase();
    return PaymentVerificationResult(
      verified: status == 'paid',
      providerId: (res['provider'] ?? providerId).toString(),
      transactionId: (res['transactionId'] ?? transactionId).toString(),
      amount: FirestoreMappers.asDouble(res['amount']),
      currency: (res['currency'] ?? 'BDT').toString(),
      status: status,
      category: (res['category'] ?? '').toString(),
      referenceId: (res['referenceId'] ?? '').toString(),
    );
  }
}

class FirebaseMonetizationRepository implements MonetizationRepository {
  FirebaseMonetizationRepository({
    required FunctionsGateway functionsGateway,
    FirebaseFirestore? firestore,
  })  : _functionsGateway = functionsGateway,
        _firestore = firestore;

  final FunctionsGateway _functionsGateway;
  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Stream<List<AssistanceRequest>> watchUserAssistanceRequests(String uid) {
    return _db
        .collection(kCollectionAssistanceRequests)
        .where('userId', isEqualTo: uid)
        .limit(100)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => _assistanceFromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  @override
  Stream<List<AssistanceRequest>> watchAllAssistanceRequests() {
    return _db
        .collection(kCollectionAssistanceRequests)
        .limit(250)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => _assistanceFromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  @override
  Stream<List<MentorBooking>> watchAllMentorBookings() {
    return _db
        .collection(kCollectionMentorBookings)
        .limit(250)
        .snapshots()
        .map((snap) {
      return snap.docs.map((d) {
        final data = d.data();
        return MentorBooking(
          id: d.id,
          mentorId: (data['mentorId'] ?? '').toString(),
          userId: (data['userId'] ?? data['studentId'] ?? '').toString(),
          packageId: (data['packageId'] ?? '').toString(),
          packageName: (data['packageName'] ?? '').toString(),
          price: FirestoreMappers.asDouble(data['price']),
          currency: (data['currency'] ?? 'BDT').toString(),
          status: MentorBookingStatus.fromString(data['status']?.toString()),
          createdAt:
              FirestoreMappers.parseDate(data['createdAt']) ?? DateTime.now(),
          scheduledFor: FirestoreMappers.parseDate(data['scheduledFor']),
          notes: (data['notes'] ?? '').toString(),
          mentorName: (data['mentorName'] ?? '').toString(),
          userName: (data['userName'] ?? '').toString(),
          durationMinutes: FirestoreMappers.asInt(data['durationMinutes']),
          commissionRate: FirestoreMappers.asDouble(
            data['commissionRate'],
            MentorCommissionCalculator.defaultCommissionRate,
          ),
          platformFee: FirestoreMappers.asDouble(data['platformFee']),
          mentorPayout: FirestoreMappers.asDouble(data['mentorPayout']),
        );
      }).toList();
    });
  }

  @override
  Stream<List<PaymentRecord>> watchAllPaymentRecords() {
    return _db.collectionGroup('payments').limit(250).snapshots().map((snap) {
      return snap.docs.map((doc) {
        final data = doc.data();
        return PaymentRecord(
          transactionId: (data['transactionId'] ?? doc.id).toString(),
          plan: (data['plan'] ?? '').toString(),
          planLabel: (data['planLabel'] ?? data['plan'] ?? 'Order').toString(),
          amount: FirestoreMappers.asDouble(data['amount']),
          currency: (data['currency'] ?? 'BDT').toString(),
          status: (data['status'] ?? 'VALID').toString(),
          provider: (data['provider'] ?? 'unknown').toString(),
          createdAt: FirestoreMappers.parseDate(data['createdAt']),
        );
      }).toList();
    });
  }

  @override
  Future<AssistanceRequest> createAssistanceRequest({
    required AssistanceServiceType serviceType,
    String? scholarshipId,
    String? scholarshipTitle,
    String? notes,
  }) async {
    final res = await _functionsGateway.call(
      'createAssistanceRequest',
      parameters: <String, dynamic>{
        'serviceType': serviceType.id,
        if (scholarshipId != null && scholarshipId.isNotEmpty)
          'scholarshipId': scholarshipId,
        if (scholarshipTitle != null && scholarshipTitle.isNotEmpty)
          'scholarshipTitle': scholarshipTitle,
        if (notes != null && notes.isNotEmpty) 'notes': notes.trim(),
      },
    );
    return AssistanceRequest(
      id: (res['requestId'] ?? '').toString(),
      userId: (res['userId'] ?? '').toString(),
      serviceType: serviceType,
      amountBdt: FirestoreMappers.asDouble(
        res['amountBdt'],
        serviceType.priceBdt.toDouble(),
      ),
      status: AssistanceRequestStatus.fromString(res['status']?.toString()),
      createdAt: DateTime.now(),
      scholarshipId: scholarshipId ?? '',
      scholarshipTitle: scholarshipTitle ?? '',
      notes: notes ?? '',
    );
  }

  @override
  Future<void> confirmAssistancePayment({
    required String requestId,
    required String valId,
    required String tranId,
  }) async {
    await _functionsGateway.call(
      'confirmAssistancePayment',
      parameters: <String, dynamic>{
        'requestId': requestId,
        'valId': valId,
        'tranId': tranId,
      },
    );
  }

  @override
  Future<void> updateAssistanceStatus({
    required String requestId,
    required AssistanceRequestStatus status,
  }) async {
    await _functionsGateway.call(
      'updateAssistanceRequestStatus',
      parameters: <String, dynamic>{
        'requestId': requestId,
        'status': status.value,
      },
    );
  }

  @override
  Future<void> confirmMentorBookingPayment({
    required String bookingId,
    required String valId,
    required String tranId,
  }) async {
    await _functionsGateway.call(
      'confirmMentorBookingPayment',
      parameters: <String, dynamic>{
        'bookingId': bookingId,
        'valId': valId,
        'tranId': tranId,
      },
    );
  }

  AssistanceRequest _assistanceFromMap(String id, Map<String, dynamic> data) {
    return AssistanceRequest(
      id: id,
      userId: (data['userId'] ?? '').toString(),
      userEmail: (data['userEmail'] ?? '').toString(),
      serviceType:
          AssistanceServiceType.fromId(data['serviceType']?.toString()),
      scholarshipId: (data['scholarshipId'] ?? '').toString(),
      scholarshipTitle: (data['scholarshipTitle'] ?? '').toString(),
      notes: (data['notes'] ?? '').toString(),
      amountBdt: FirestoreMappers.asDouble(data['amountBdt']),
      currency: (data['currency'] ?? 'BDT').toString(),
      status: AssistanceRequestStatus.fromString(data['status']?.toString()),
      paymentProvider: (data['paymentProvider'] ?? '').toString(),
      transactionId: (data['transactionId'] ?? '').toString(),
      assignedStaffUid: (data['assignedStaffUid'] ?? '').toString(),
      createdAt:
          FirestoreMappers.parseDate(data['createdAt']) ?? DateTime.now(),
      updatedAt: FirestoreMappers.parseDate(data['updatedAt']),
    );
  }
}
