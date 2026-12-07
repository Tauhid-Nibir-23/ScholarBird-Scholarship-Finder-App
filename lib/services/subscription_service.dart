/// Streams the current user's subscription model from Firestore and exposes
/// a Cloud-Function-backed demo premium activation path.
///
/// Previous versions of this file POSTed to a separate Python backend at
/// `/api/payment/direct-activate`. That backend was never deployed and the
/// premium upgrade flow has been migrated to the `grantPremiumDemo` Cloud
/// Function (see `functions/index.js`). This file now:
///   * exposes a single reactive stream of the user's subscription document,
///   * exposes an `activatePremiumDemo` method that calls the Cloud Function
///     via `FirebaseFunctions.httpsCallable`.
///
/// No HTTP client, no env vars, no platform-specific loopback URLs.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/subscription_model.dart';

/// Signals an expected failure for the UI to present.
class PaymentException implements Exception {
  const PaymentException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Result envelope returned by `SubscriptionService.activatePremiumDemo`.
///
/// Mirrors the JSON shape produced by the `grantPremiumDemo` Cloud Function
/// (`{ status, transactionId, plan, expiry, alreadyPremium }`) so the UI can
/// react to either the first activation or a no-op duplicate.
class PremiumActivationResult {
  const PremiumActivationResult({
    required this.status,
    required this.transactionId,
    required this.plan,
    required this.expiry,
    required this.alreadyPremium,
  });

  final String status;
  final String transactionId;
  final String plan;
  final DateTime expiry;
  final bool alreadyPremium;

  bool get isPremium => status.toUpperCase() == 'PREMIUM';
}

/// Reads subscription state from Firestore and activates premium via the
/// `grantPremiumDemo` Cloud Function.
class SubscriptionService {
  SubscriptionService({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  /// Streams the current user's subscription model from Firestore.
  Stream<SubscriptionModel> watch() {
    final u = FirebaseAuth.instance.currentUser;
    return u == null
        ? Stream.value(const SubscriptionModel(status: 'free'))
        : _db
            .collection('users')
            .doc(u.uid)
            .snapshots()
            .map((d) => SubscriptionModel.fromMap(d.data() ?? {}));
  }

  /// Forces a single one-shot re-read of the user's subscription document.
  /// Used by the provider's `refresh` hook to surface the latest canonical
  /// state without waiting for the snapshot stream.
  Future<SubscriptionModel> refresh() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) {
      return const SubscriptionModel(status: 'free');
    }
    final snapshot = await _db.collection('users').doc(u.uid).get();
    return SubscriptionModel.fromMap(snapshot.data() ?? const {});
  }

  /// Calls the `grantPremiumDemo` Cloud Function. The function is the single
  /// sanctioned writer of `users/{uid}.subscriptionStatus` — clients cannot
  /// flip that field directly because the Firestore rule blocks it. The
  /// function derives the target uid from `request.auth.uid`, validates the
  /// plan id against an allowlist, and writes a synthetic transaction record
  /// under `users/{uid}/payments/`.
  Future<PremiumActivationResult> activatePremiumDemo({
    required SubscriptionPlan plan,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const PaymentException(
        'User must be logged in to upgrade subscription.',
      );
    }

    try {
      final callable =
          _functions.httpsCallable('grantPremiumDemo');
      final response = await callable.call<Map<String, dynamic>>({
        'plan': plan.id,
        'amount': plan.amount,
        'currency': 'BDT',
      });
      final data = response.data;
      final expiry = DateTime.tryParse(
            data['expiry']?.toString() ?? '',
          ) ??
          DateTime.now().add(Duration(days: plan.durationDays));
      return PremiumActivationResult(
        status: data['status']?.toString() ?? 'PREMIUM',
        transactionId:
            data['transactionId']?.toString() ?? 'demo_${user.uid}',
        plan: data['plan']?.toString() ?? plan.id,
        expiry: expiry,
        alreadyPremium: data['alreadyPremium'] == true,
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('[SubscriptionService] grantPremiumDemo error: $e\n$st');
      throw PaymentException(_mapFunctionsError(e));
    } catch (e, st) {
      debugPrint('[SubscriptionService] grantPremiumDemo unexpected: $e\n$st');
      throw PaymentException('Premium activation failed: $e');
    }
  }

  String _mapFunctionsError(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unauthenticated':
        return 'Please log in again to upgrade your subscription.';
      case 'invalid-argument':
        return e.message ?? 'The selected plan is not available.';
      case 'not-found':
        return 'Your account profile could not be found. Please sign in again.';
      case 'failed-precondition':
        return e.message ??
            'Your account is not in a state that allows premium activation.';
      case 'permission-denied':
        return 'You do not have permission to perform this action.';
      default:
        return e.message ?? 'Premium activation failed (${e.code}).';
    }
  }
}
