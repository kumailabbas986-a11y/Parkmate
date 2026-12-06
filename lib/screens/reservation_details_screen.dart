import 'package:material_ui/material_ui.dart';

import '../models/parking_spot.dart';
import '../models/reservation.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import 'checkout_screen.dart';

class ReservationDetailsScreen extends StatefulWidget {
  const ReservationDetailsScreen({
    super.key,
    required this.reservation,
    this.spot,
  });

  final Reservation reservation;
  final ParkingSpot? spot;

  @override
  State<ReservationDetailsScreen> createState() =>
      _ReservationDetailsScreenState();
}

class _ReservationDetailsScreenState extends State<ReservationDetailsScreen> {
  late final Reservation _reservation = widget.reservation;
  bool _busy = false;

  ParkingSpot? get _spot => _reservation.spot ?? widget.spot;

  Future<void> _pay() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CheckoutScreen(reservation: _reservation, spot: _spot),
      ),
    );
    if (!mounted) return;
    if (changed == true) Navigator.of(context).pop(true);
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel reservation?'),
        content: Text(
          _reservation.paymentStatus == 'paid'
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
    setState(() => _busy = true);
    try {
      final updated = await ApiClient.instance.cancelReservation(
        _reservation.id,
      );
      if (!mounted) return;
      final message = updated.paymentStatus == 'refund_pending'
          ? 'Reservation cancelled. Your refund is being processed.'
          : 'Reservation cancelled.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reservation = _reservation;
    final spot = _spot;
    final statusColor = _statusColor(reservation.status);
    final canPay = reservation.isPendingPayment;
    final canCancel =
        reservation.status == 'pending_approval' ||
        reservation.status == 'pending_payment' ||
        reservation.status == 'confirmed';

    return Scaffold(
      appBar: AppBar(title: const Text('Reservation details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.white,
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
                          size: 25,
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
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _statusIcon(reservation.status),
                              color: statusColor,
                              size: 12,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              reservation.statusLabel,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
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
                        Icon(
                          _statusIcon(reservation.status),
                          color: statusColor,
                          size: 17,
                        ),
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
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Reservation'),
            const SizedBox(height: 10),
            _DetailsCard(
              children: [
                _InfoRow(
                  icon: Icons.schedule_rounded,
                  label: 'Starts',
                  value: _formatDateTime(reservation.startsAt),
                ),
                _InfoRow(
                  icon: Icons.event_available_rounded,
                  label: 'Ends',
                  value: _formatDateTime(reservation.endsAt),
                ),
                _InfoRow(
                  icon: Icons.timelapse_rounded,
                  label: 'Duration',
                  value:
                      '${reservation.hours} ${reservation.hours == 1 ? 'hour' : 'hours'}',
                ),
                _InfoRow(
                  icon: Icons.payments_outlined,
                  label: 'Total price',
                  value: 'Rs. ${reservation.totalPrice}',
                ),
                _InfoRow(
                  icon: Icons.receipt_long_rounded,
                  label: 'Payment',
                  value: reservation.paymentLabel,
                ),
                _InfoRow(
                  icon: Icons.calendar_today_rounded,
                  label: 'Booked on',
                  value: _formatDateTime(reservation.createdAt),
                ),
                if (reservation.isPendingPayment ||
                    reservation.isPendingApproval)
                  _InfoRow(
                    icon: Icons.timer_outlined,
                    label: reservation.isPendingApproval
                        ? 'Request expires'
                        : 'Hold expires',
                    value: _formatDateTime(reservation.expiresAt),
                  ),
                _InfoRow(
                  icon: Icons.tag_rounded,
                  label: 'Booking ID',
                  value: reservation.id,
                ),
              ],
            ),
            if (spot != null) ...[
              const SizedBox(height: 22),
              const _SectionTitle('Parking spot'),
              const SizedBox(height: 10),
              _DetailsCard(
                children: [
                  _InfoRow(
                    icon: Icons.place_outlined,
                    label: 'Address',
                    value: spot.address,
                  ),
                  _InfoRow(
                    icon: Icons.star_rounded,
                    label: 'Rating',
                    value: '${spot.rating.toStringAsFixed(1)} / 5',
                  ),
                  _InfoRow(
                    icon: Icons.directions_car_rounded,
                    label: 'Vehicle types',
                    value: spot.vehicleTypes,
                  ),
                  _InfoRow(
                    icon: spot.isCovered
                        ? Icons.garage_rounded
                        : Icons.wb_sunny_outlined,
                    label: 'Type',
                    value:
                        '${spot.isCovered ? 'Covered' : 'Outdoor'} · Rs. ${spot.hourlyRate}/hr',
                  ),
                ],
              ),
            ],
            if (canPay || canCancel) ...[
              const SizedBox(height: 24),
              if (canPay)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _pay,
                    icon: const Icon(Icons.lock_outline_rounded, size: 17),
                    label: const Text('Pay now'),
                  ),
                ),
              if (canPay && canCancel) const SizedBox(height: 10),
              if (canCancel)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _busy ? null : _cancel,
                    child: const Text('Cancel reservation'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  static Color _statusColor(String status) {
    return switch (status) {
      'confirmed' => AppColors.tealDark,
      'pending_approval' => AppColors.orange,
      'pending_payment' => AppColors.orange,
      'rejected' => const Color(0xFFB5473F),
      'cancelled' || 'expired' => AppColors.secondaryText,
      _ => AppColors.tealDark,
    };
  }

  static IconData _statusIcon(String status) {
    return switch (status) {
      'confirmed' => Icons.check_circle_rounded,
      'pending_approval' => Icons.hourglass_top_rounded,
      'pending_payment' => Icons.schedule_rounded,
      'rejected' => Icons.block_rounded,
      'cancelled' => Icons.cancel_outlined,
      'expired' => Icons.timer_off_outlined,
      _ => Icons.info_outline_rounded,
    };
  }

  static String _statusMessage(Reservation reservation) {
    return switch (reservation.status) {
      'pending_approval' =>
        'Waiting for the campus provider to approve your request. '
            'You can pay as soon as it is approved.',
      'pending_payment' =>
        'Complete payment before the hold expires to confirm your space.',
      'confirmed' => 'Your parking space is confirmed.',
      'rejected' =>
        reservation.rejectionReason == null
            ? 'The campus provider declined this request.'
            : 'The campus provider declined this request: '
                  '${reservation.rejectionReason}',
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 20, color: AppColors.border),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.mint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, color: AppColors.tealDark, size: 16),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
