import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/parking_spot.dart';
import '../models/reservation.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.reservation, this.spot});

  final Reservation reservation;
  final ParkingSpot? spot;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen>
    with WidgetsBindingObserver {
  late Reservation _reservation;
  PaymentInfo? _payment;
  Timer? _pollTimer;
  Timer? _clockTimer;
  bool _startingCheckout = false;
  bool _checkingStatus = false;
  bool _openedCheckout = false;
  String? _error;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _reservation = widget.reservation;
    WidgetsBinding.instance.addObserver(this);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _payment != null) {
      _checkStatus(silent: true);
    }
  }

  bool get _holdExpired =>
      _reservation.isPendingPayment && _reservation.expiresAt.isBefore(_now);

  Future<void> _startCheckout() async {
    if (_startingCheckout) return;
    setState(() {
      _startingCheckout = true;
      _error = null;
    });
    try {
      final session = await ApiClient.instance.createCheckout(_reservation.id);
      if (!mounted) return;
      setState(() {
        _payment = session.payment;
        _reservation = session.reservation;
      });
      final url = session.payment.checkoutUrl;
      if (url == null || url.isEmpty) {
        throw ApiException('The payment link is missing. Try again.');
      }
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (!launched) {
        setState(
          () => _error = 'Could not open the payment page. Please try again.',
        );
        return;
      }
      setState(() => _openedCheckout = true);
      _startPolling();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not start the payment. Try again.');
      }
    } finally {
      if (mounted) setState(() => _startingCheckout = false);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkStatus(silent: true);
    });
  }

  Future<void> _checkStatus({bool silent = false}) async {
    final payment = _payment;
    if (payment == null || _checkingStatus) return;
    if (!silent) setState(() => _checkingStatus = true);
    try {
      final result = await ApiClient.instance.refreshPaymentStatus(payment.id);
      if (!mounted) return;
      setState(() {
        _payment = result.payment;
        _reservation = result.reservation;
        _error = null;
      });
      if (result.payment.status == 'succeeded' ||
          result.reservation.status == 'confirmed') {
        _pollTimer?.cancel();
        await _showSuccess();
      } else if (result.payment.status == 'failed') {
        _pollTimer?.cancel();
        if (mounted) {
          setState(
            () => _error = 'The payment was not completed. You can try the checkout again.',
          );
        }
      } else if (result.reservation.status == 'expired') {
        _pollTimer?.cancel();
        if (mounted) {
          setState(
            () => _error = 'The payment hold expired and the space was released. Please reserve again.',
          );
        }
      }
    } on ApiException catch (error) {
      if (mounted && !silent) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _checkingStatus = false);
    }
  }

  Future<void> _showSuccess() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.check_circle_rounded,
          color: AppColors.teal,
          size: 42,
        ),
        title: const Text('Payment confirmed'),
        content: Text(
          'Your parking at ${widget.spot?.name ?? 'this location'} is booked '
          'for ${_reservation.hours} ${_reservation.hours == 1 ? 'hour' : 'hours'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _cancelReservation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel reservation?'),
        content: const Text(
          'The parking space will be released. Any completed payment is refunded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel reservation'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ApiClient.instance.cancelReservation(_reservation.id);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot;
    final paid = _payment?.status == 'succeeded';
    final remaining = _reservation.expiresAt.difference(_now);
    final minutesLeft = remaining.inMinutes.clamp(0, 999);
    final secondsLeft = remaining.inSeconds.clamp(0, 59);

    return Scaffold(
      appBar: AppBar(title: const Text('Complete payment')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.mint,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          spot?.isCovered == true
                              ? Icons.garage_rounded
                              : Icons.local_parking_rounded,
                          color: AppColors.tealDark,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              spot?.name ?? 'Parking reservation',
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              spot?.landmark ?? '',
                              style: const TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 16),
                  _SummaryRow(
                    label: 'Starts',
                    value: _formatDateTime(_reservation.startsAt),
                  ),
                  const SizedBox(height: 10),
                  _SummaryRow(
                    label: 'Duration',
                    value:
                        '${_reservation.hours} ${_reservation.hours == 1 ? 'hour' : 'hours'}',
                  ),
                  const SizedBox(height: 10),
                  _SummaryRow(label: 'Status', value: _reservation.statusLabel),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: AppColors.border),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(
                          color: AppColors.secondaryText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Rs. ${_reservation.totalPrice}',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_reservation.isPendingPayment && !_holdExpired) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.timer_outlined,
                      color: AppColors.tealDark,
                      size: 20,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Space held for $minutesLeft:${secondsLeft.toString().padLeft(2, '0')}. '
                        'Complete payment before the hold expires.',
                        style: const TextStyle(
                          color: AppColors.tealDark,
                          fontSize: 12,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              _ErrorBanner(message: _error!),
            ],
            if (_openedCheckout) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text(
                  'Finish the payment in the browser, then return here. '
                  'ParkMate checks the payment status automatically.',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            if (paid)
              const Center(
                child: Text(
                  'Payment confirmed',
                  style: TextStyle(
                    color: AppColors.tealDark,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            else if (_reservation.isPendingPayment && !_holdExpired)
              ElevatedButton.icon(
                onPressed: _startingCheckout || _checkingStatus
                    ? null
                    : _startCheckout,
                icon: _startingCheckout
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_outline_rounded, size: 19),
                label: Text(
                  _payment == null ? 'Pay now' : 'Reopen payment page',
                ),
              ),
            if (_openedCheckout) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _checkingStatus ? null : _checkStatus,
                icon: _checkingStatus
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 19),
                label: const Text('Check payment status'),
              ),
            ],
            if (_reservation.isPendingPayment) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: _cancelReservation,
                child: const Text('Cancel reservation'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatDateTime(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = date.hour == 0
        ? 12
        : date.hour > 12
        ? date.hour - 12
        : date.hour;
    final minute = date.minute.toString().padLeft(2, '0');
    final suffix = date.hour >= 12 ? 'PM' : 'AM';
    return '${date.day} ${months[date.month - 1]} ${date.year}, $hour:$minute $suffix';
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 12,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3C6C1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFB5473F),
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF8A352F),
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
