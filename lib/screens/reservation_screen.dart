import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/parking_spot.dart';
import '../models/reservation.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import 'checkout_screen.dart';
import 'reservation_details_screen.dart';

class ReservationScreen extends StatefulWidget {
  const ReservationScreen({super.key});

  @override
  State<ReservationScreen> createState() => _ReservationScreenState();
}

class _ReservationScreenState extends State<ReservationScreen> {
  List<Reservation> _reservations = const [];
  Map<String, ParkingSpot> _spots = const {};
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final reservationsFuture = ApiClient.instance.fetchReservations();
      final spotsFuture = ApiClient.instance.fetchSpots();
      final reservations = await reservationsFuture;
      final spots = await spotsFuture;
      if (!mounted) return;
      setState(() {
        _spots = {for (final spot in spots) spot.id: spot};
        _reservations = reservations.map((reservation) {
          final spot = reservation.spot ?? _spots[reservation.spotId];
          return spot == null ? reservation : reservation.withSpot(spot);
        }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _loading = false;
      });
      unawaited(
        ApiClient.instance.markSectionSeen('reservations').catchError((_) {}),
      );
    } on ApiException catch (error) {
      if (!mounted || silent) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || silent) return;
      setState(() {
        _error = 'Could not load your reservations.';
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _pay(Reservation reservation) async {
    final spot = reservation.spot ?? _spots[reservation.spotId];
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CheckoutScreen(reservation: reservation, spot: spot),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openDetails(Reservation reservation) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReservationDetailsScreen(
          reservation: reservation,
          spot: reservation.spot ?? _spots[reservation.spotId],
        ),
      ),
    );
    if (changed == true && mounted) _load();
  }

  Future<void> _cancel(Reservation reservation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel reservation?'),
        content: Text(
          reservation.paymentStatus == 'paid'
              ? 'Your payment will be refunded and the parking space released.'
              : 'The parking space will be released.',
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
      final updated = await ApiClient.instance.cancelReservation(
        reservation.id,
      );
      if (!mounted) return;
      final message = updated.paymentStatus == 'refund_pending'
          ? 'Reservation cancelled. Your refund is being processed.'
          : 'Reservation cancelled.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My reservations'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _LoadError(message: _error!, onRetry: _load)
            : _reservations.isEmpty
            ? _EmptyReservations(
                onFindParking: () => Navigator.of(context).pop(),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
                  itemCount: _reservations.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your parking',
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(fontSize: 25),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'You have ${_reservations.length} '
                              '${_reservations.length == 1 ? 'reservation' : 'reservations'}.',
                              style: const TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final reservation = _reservations[index - 1];
                    return _ReservationCard(
                      reservation: reservation,
                      spot: reservation.spot,
                      onTap: () => _openDetails(reservation),
                      onPay: reservation.isPendingPayment
                          ? () => _pay(reservation)
                          : null,
                      onCancel:
                          reservation.status == 'pending_approval' ||
                              reservation.status == 'pending_payment' ||
                              reservation.status == 'confirmed'
                          ? () => _cancel(reservation)
                          : null,
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard({
    required this.reservation,
    required this.spot,
    required this.onTap,
    this.onPay,
    this.onCancel,
  });

  final Reservation reservation;
  final ParkingSpot? spot;
  final VoidCallback onTap;
  final VoidCallback? onPay;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (reservation.status) {
      'confirmed' => AppColors.tealDark,
      'pending_approval' => AppColors.orange,
      'pending_payment' => AppColors.orange,
      'rejected' => const Color(0xFFB5473F),
      'cancelled' || 'expired' => AppColors.secondaryText,
      _ => AppColors.tealDark,
    };
    final statusIcon = switch (reservation.status) {
      'confirmed' => Icons.check_circle_rounded,
      'pending_approval' => Icons.hourglass_top_rounded,
      'pending_payment' => Icons.schedule_rounded,
      'rejected' => Icons.block_rounded,
      'cancelled' => Icons.cancel_outlined,
      'expired' => Icons.timer_off_outlined,
      _ => Icons.info_outline_rounded,
    };

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(19),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.mint,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      spot?.isCovered == true
                          ? Icons.garage_rounded
                          : Icons.local_parking_rounded,
                      color: AppColors.tealDark,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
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
                        const SizedBox(height: 5),
                        Text(
                          spot?.landmark ?? 'Parking spot',
                          style: const TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(
                    label: reservation.statusLabel,
                    color: statusColor,
                    icon: statusIcon,
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.secondaryText,
                    size: 18,
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 17),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _statusMessage(reservation),
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (reservation.paymentStatus == 'refund_pending')
                      const Text(
                        'Refund pending',
                        style: TextStyle(
                          color: AppColors.orange,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Expanded(
                    child: _ReservationDetail(
                      icon: Icons.schedule_rounded,
                      label: 'STARTS',
                      value: _formatDateTime(reservation.startsAt),
                    ),
                  ),
                  Expanded(
                    child: _ReservationDetail(
                      icon: Icons.timelapse_rounded,
                      label: 'DURATION',
                      value:
                          '${reservation.hours} ${reservation.hours == 1 ? 'hour' : 'hours'}',
                    ),
                  ),
                  Expanded(
                    child: _ReservationDetail(
                      icon: Icons.payments_outlined,
                      label: 'TOTAL',
                      value: 'Rs. ${reservation.totalPrice}',
                    ),
                  ),
                ],
              ),
              if (onPay != null || onCancel != null) ...[
                const SizedBox(height: 15),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (onPay != null)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: onPay,
                          icon: const Icon(
                            Icons.lock_outline_rounded,
                            size: 17,
                          ),
                          label: const Text('Pay now'),
                        ),
                      ),
                    if (onPay != null && onCancel != null)
                      const SizedBox(width: 10),
                    if (onCancel != null)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onCancel,
                          child: const Text('Cancel'),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _statusMessage(Reservation reservation) {
    return switch (reservation.status) {
      'pending_approval' =>
        'Waiting for the campus provider to approve your request.',
      'pending_payment' =>
        'Complete payment before the hold expires to confirm your space.',
      'confirmed' => 'Your parking space is confirmed.',
      'rejected' =>
        reservation.rejectionReason == null
            ? 'The campus provider declined this request.'
            : 'Declined: ${reservation.rejectionReason}',
      'cancelled' =>
        reservation.paymentStatus == 'refund_pending'
            ? 'Reservation cancelled. The refund is being processed.'
            : 'This reservation was cancelled.',
      'expired' => 'The payment hold expired and the space was released.',
      'completed' => 'This parking session has been completed.',
      _ => reservation.statusLabel,
    };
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
    return '${date.day} ${months[date.month - 1]}, $hour:$minute $suffix';
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReservationDetail extends StatelessWidget {
  const _ReservationDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.teal, size: 15),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.secondaryText,
                fontSize: 8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.secondaryText,
              size: 42,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.secondaryText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyReservations extends StatelessWidget {
  const _EmptyReservations({required this.onFindParking});

  final VoidCallback onFindParking;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: AppColors.mint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bookmark_border_rounded,
                color: AppColors.teal,
                size: 31,
              ),
            ),
            const SizedBox(height: 17),
            const Text(
              'No reservations yet',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'When you reserve a parking spot, its location and payment status will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onFindParking,
              icon: const Icon(Icons.search_rounded),
              label: const Text('Find parking'),
            ),
          ],
        ),
      ),
    );
  }
}
