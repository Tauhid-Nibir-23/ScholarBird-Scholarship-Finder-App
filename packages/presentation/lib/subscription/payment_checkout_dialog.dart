import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:url_launcher/url_launcher.dart';

/// Launches a server-created SSLCommerz payment session and tracks backend
/// transaction status (`pending` / `processing` / `paid` / `failed` /
/// `cancelled` / `refunded`) without ever trusting client redirects.
Future<PaymentVerificationResult?> runSslCommerzCheckoutFlow(
  BuildContext context, {
  required PaidServiceCategory category,
  required String referenceId,
  required double expectedAmountBdt,
  required String itemTitle,
  String? idempotencyKey,
}) async {
  final gateway = ScholarBirdScope.of(context).paymentGateway;
  if (gateway == null || !gateway.isConfigured) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content:
            Text('Online payment gateway is not configured in this build.'),
      ),
    );
    return null;
  }

  final effectiveIdempotencyKey =
      (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          ? idempotencyKey.trim()
          : 'sb_${category.id}_$referenceId';

  late final PaymentCheckoutSession session;
  try {
    session = await gateway.createCheckout(
      category: category,
      referenceId: referenceId,
      expectedAmountBdt: expectedAmountBdt,
      idempotencyKey: effectiveIdempotencyKey,
    );
  } catch (e) {
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not start payment session: $e')),
    );
    return null;
  }

  if (!session.configured || (session.checkoutUrl ?? '').isEmpty) {
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          session.statusMessage.isNotEmpty
              ? session.statusMessage
              : 'Gateway checkout URL unavailable.',
        ),
      ),
    );
    return null;
  }

  final uri = Uri.tryParse(session.checkoutUrl!);
  if (uri != null && uri.scheme.toLowerCase() == 'https') {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException catch (_) {
      // Fallback: keep status dialog open with Open Checkout / Clipboard copy.
    }
  }
  if (!context.mounted) return null;

  return showDialog<PaymentVerificationResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SslCommerzStatusDialog(
      gateway: gateway,
      session: session,
      itemTitle: itemTitle,
    ),
  );
}

class _SslCommerzStatusDialog extends StatefulWidget {
  const _SslCommerzStatusDialog({
    required this.gateway,
    required this.session,
    required this.itemTitle,
  });

  final PaymentGatewayProvider gateway;
  final PaymentCheckoutSession session;
  final String itemTitle;

  @override
  State<_SslCommerzStatusDialog> createState() =>
      _SslCommerzStatusDialogState();
}

class _SslCommerzStatusDialogState extends State<_SslCommerzStatusDialog> {
  bool _checking = false;
  PaymentVerificationResult? _latest;
  String? _error;

  String get _status =>
      (_latest?.status ?? widget.session.status).toLowerCase();

  ScholarBirdTone get _tone => switch (_status) {
        'paid' => ScholarBirdTone.success,
        'failed' || 'cancelled' || 'refunded' => ScholarBirdTone.danger,
        _ => ScholarBirdTone.warning,
      };

  Future<void> _refreshStatus() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final result = await widget.gateway.checkTransactionStatus(
        transactionId: widget.session.transactionId,
      );
      if (!mounted) return;
      setState(() {
        _latest = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Status check failed: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _reopenGateway() async {
    final url = widget.session.checkoutUrl;
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checkout link copied to clipboard.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusUpper = _status.toUpperCase();
    final isSettled = _status == 'paid';

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.verified_user_outlined,
              color: ScholarBirdColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'SSLCommerz Checkout',
              style: AppText.title,
            ),
          ),
          ScholarBirdStatusBadge(label: statusUpper, tone: _tone),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.itemTitle, style: AppText.title),
          const SizedBox(height: 6),
          Text(
            '${widget.session.currency} ${widget.session.amount.toStringAsFixed(0)} · Ref: ${widget.session.transactionId}',
            style: AppText.caption,
          ),
          const SizedBox(height: 12),
          Text(
            switch (_status) {
              'paid' =>
                'Server IPN confirmed your payment and activated access.',
              'failed' =>
                'Payment failed at the gateway. No charges or entitlements were applied.',
              'cancelled' => 'Checkout was cancelled before payment completed.',
              'refunded' => 'This transaction has been refunded.',
              _ =>
                'Complete payment in your browser, then tap "Refresh Status". Access activates automatically only after SSLCommerz IPN verification.',
            },
            style: AppText.body,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppText.caption.copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
      actions: [
        if (!isSettled && _status != 'failed' && _status != 'cancelled')
          TextButton(
            onPressed: _checking ? null : _reopenGateway,
            child: const Text('Open Checkout'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_latest),
          child: Text(isSettled ? 'Done' : 'Close'),
        ),
        if (!isSettled)
          ElevatedButton(
            onPressed: _checking ? null : _refreshStatus,
            child: Text(_checking ? 'Checking…' : 'Refresh Status'),
          ),
      ],
    );
  }
}
