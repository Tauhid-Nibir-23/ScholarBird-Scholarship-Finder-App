// App-wide subscription state provider.
//
// Wraps [SubscriptionService.watch] in a [ChangeNotifier] so any widget
// listening via `context.watch<SubscriptionProvider>()` (or `Selector`)
// automatically rebuilds when Firestore updates the user's subscription
// document -- no app restart, no manual refetch, no duplicate streams.
//
// Architecture overview:
//   * [SubscriptionService] -- talks to Firestore + the `grantPremiumDemo`
//     Cloud Function. The previous Python backend HTTP bridge has been
//     removed entirely; activation is server-authoritative via the Cloud
//     Function so the Firestore rule that blocks clients from writing
//     subscriptionStatus / subscriptionPlan / subscriptionExpiry remains
//     effective.
//   * [SubscriptionProvider] -- exposes a single, reactive view of the
//     current user's subscription to the entire widget tree. Firestore is
//     the source of truth; SharedPreferences is an offline cache so the
//     user remains premium across reloads even when offline.
//   * [PremiumGuard] / [UpgradeDialog] -- declarative UI gate that consults
//     this provider before showing premium content.
//
// The provider also exposes [refresh] so the upgrade screen can force a
// re-read after a successful activation, even before Firestore's snapshot
// listener catches up.
library;

import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/subscription_model.dart';
import 'subscription_service.dart';

/// Single source of truth for the signed-in user's subscription state.
class SubscriptionProvider extends ChangeNotifier {
  SubscriptionProvider({SubscriptionService? service})
      : _service = service ?? SubscriptionService();

  final SubscriptionService _service;

  StreamSubscription<SubscriptionModel>? _subscription;
  StreamSubscription<User?>? _authSubscription;
  SubscriptionModel _subscriptionModel =
      const SubscriptionModel(status: 'free');
  bool _isLoading = true;

  /// SharedPreferences key used to persist the offline cache of the
  /// server-authoritative subscription record.
  static const String _prefsKey = 'scholarbird.local_subscription.v1';

  /// `true` until the first snapshot from Firestore has been delivered.
  bool get isLoading => _isLoading;

  /// The latest subscription snapshot (defaults to a free-tier model).
  SubscriptionModel get subscription => _subscriptionModel;

  /// `true` when the user currently holds an active premium subscription.
  bool get isPremium => _subscriptionModel.isPremium;

  /// Plan identifier (e.g. 'pro_monthly') or `null` for free.
  String? get planId => _subscriptionModel.plan;

  /// Days remaining before the subscription expires (>= 0).
  int get daysRemaining => _subscriptionModel.daysRemaining;

  /// Expiry timestamp, if any.
  DateTime? get expiry => _subscriptionModel.expiry;

  /// Legacy flag kept for UI compatibility. Always `true` because the
  /// in-process demo activation flows through the Cloud Function rather
  /// than an external payment gateway.
  bool get isDemoMode => true;

  /// Begins listening to Firestore and hydrating any cached subscription.
  /// Idempotent -- calling it again restarts the underlying stream so it
  /// always points at the current signed-in user.
  void start() {
    _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen((_) {
      _startForCurrentUser();
    });
    _startForCurrentUser();
  }

  /// Rebinds after Firebase restores, changes, or clears the signed-in user.
  /// This keeps all premium-aware screens synchronized after startup.
  void _startForCurrentUser() {
    _hydrateLocalDemo();
    _subscription?.cancel();
    _isLoading = true;
    notifyListeners();

    _subscription = _service.watch().listen(
      (model) {
        // Firestore is the source of truth. If the cached local demo
        // already claims premium but Firestore still says free (the common
        // case immediately after a demo activation, before the snapshot
        // round-trips back through the listener), keep the in-memory
        // premium state so the UI does not flicker. As soon as Firestore
        // confirms, we use the canonical record.
        if (model.status == 'free' && _subscriptionModel.isPremium) {
          // Hold the in-memory premium until the Firestore snapshot
          // catches up with the activation we just wrote.
        } else {
          _subscriptionModel = model;
        }
        _isLoading = false;
        notifyListeners();
      },
      onError: (Object error) {
        debugPrint('[SubscriptionProvider] watch error: $error');
        // Do not clobber an active local-only demo on a transient Firestore
        // failure -- just stop showing the loading spinner.
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  /// Forces a one-shot re-read of the user's subscription document.
  Future<void> refresh() async {
    await _service.refresh();
    _isLoading = false;
    notifyListeners();
  }

  /// Activates premium via the `grantPremiumDemo` Cloud Function.
  ///
  /// Firestore rules forbid clients from writing `subscriptionStatus` /
  /// `subscriptionPlan` / `subscriptionExpiry` on `users/{uid}`, so the
  /// Cloud Function (running with admin credentials) is the only sanctioned
  /// writer. After the function succeeds, the existing Firestore snapshot
  /// listener delivers the canonical record to every widget.
  ///
  /// Order of operations:
  ///   1. Call the Cloud Function. If it throws, surface the error and
  ///      leave the user on the free tier.
  ///   2. Optimistically flip the in-memory model so the UI updates without
  ///      waiting for the snapshot round-trip.
  ///   3. Persist the same record to SharedPreferences so cold starts
  ///      remain premium until the Firestore listener catches up.
  Future<void> activateLocalDemo({required SubscriptionPlan plan}) async {
    final now = DateTime.now();

    // 1) Server-authoritative activation via Cloud Function.
    PremiumActivationResult result;
    try {
      result = await _service.activatePremiumDemo(plan: plan);
    } on PaymentException catch (error, st) {
      debugPrint('[SubscriptionProvider] activateLocalDemo failed: '
          '$error\n$st');
      _isLoading = false;
      notifyListeners();
      rethrow;
    } catch (error, st) {
      debugPrint(
          '[SubscriptionProvider] activateLocalDemo unexpected: $error\n$st');
      _isLoading = false;
      notifyListeners();
      rethrow;
    }

    // 2) Build the optimistic in-memory model from the cloud-authoritative
    //    result so plan / expiry / transactionId all match what the server
    //    just wrote.
    final model = SubscriptionModel(
      status: 'premium',
      plan: plan.id,
      start: now,
      expiry: result.expiry,
      gateway: 'demo',
      paymentId: result.transactionId,
      transactionId: result.transactionId,
    );

    _subscriptionModel = model;
    _isLoading = false;
    notifyListeners();

    // 3) Persist to SharedPreferences as an offline cache so cold starts
    //    stay premium until the canonical Firestore snapshot catches up.
    await _persistLocalDemo(model);
  }

  /// Drops the user back to the free tier (in-app only).
  ///
  /// Firestore rules also block clients from clearing `subscriptionStatus`,
  /// so an in-app reset is intentionally local-only: it flips the UI
  /// immediately and clears the offline cache, but it does NOT attempt to
  /// rewrite the canonical Firestore record. The server-managed premium
  /// state (if any) remains in place and will be picked back up the next
  /// time the snapshot listener delivers it.
  Future<void> resetLocalDemo() async {
    const model = SubscriptionModel(status: 'free');

    // In-memory first so the UI flips immediately.
    _subscriptionModel = model;
    _isLoading = false;
    notifyListeners();

    // Clear the offline cache.
    await _clearLocalDemo();
  }

  /// Restores a previously cached subscription so a cold start shows the
  /// user as premium until the Firestore snapshot confirms.
  Future<void> _hydrateLocalDemo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) {
        return;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final restored = SubscriptionModel.fromStoredMap(map);
      if (restored.isPremium) {
        _subscriptionModel = restored;
      }
    } on Exception catch (error) {
      debugPrint('[SubscriptionProvider] hydrate local demo error: $error');
    }
  }

  /// Persists the supplied [model] (defaults to the current in-memory
  /// state) to SharedPreferences.
  Future<void> _persistLocalDemo([SubscriptionModel? model]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = (model ?? _subscriptionModel).toMap();
      await prefs.setString(_prefsKey, jsonEncode(payload));
    } on Exception catch (error) {
      debugPrint('[SubscriptionProvider] persist local demo error: $error');
    }
  }

  Future<void> _clearLocalDemo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } on Exception catch (error) {
      debugPrint('[SubscriptionProvider] clear local demo error: $error');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }
}
