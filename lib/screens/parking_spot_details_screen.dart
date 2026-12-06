import 'package:material_ui/material_ui.dart';

import '../models/parking_spot.dart';
import '../models/reservation.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import 'checkout_screen.dart';

class ParkingSpotDetailsScreen extends StatefulWidget {
  const ParkingSpotDetailsScreen({super.key, required this.spot});

  final ParkingSpot spot;

  @override
  State<ParkingSpotDetailsScreen> createState() =>
      _ParkingSpotDetailsScreenState();
}

class _ParkingSpotDetailsScreenState extends State<ParkingSpotDetailsScreen> {
  bool _reserving = false;

  ParkingSpot get spot => widget.spot;

  Future<void> _reserve() async {
    if (_reserving) return;
    final options = await showModalBottomSheet<_ReservationOptions>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.page,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ReservationOptionsSheet(spot: spot),
    );
    if (options == null || !mounted) return;

    setState(() => _reserving = true);
    try {
      final reservation = await ApiClient.instance.createReservation(
        spotId: spot.id,
        startsAt: options.startsAt,
        hours: options.hours,
      );
      if (!mounted) return;
      if (reservation.isPendingApproval) {
        await _showAwaitingApproval(reservation);
        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      }
      final completed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CheckoutScreen(
            reservation: reservation,
            spot: reservation.spot ?? spot,
          ),
        ),
      );
      if (!mounted) return;
      if (completed == true) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _reserving = false);
    }
  }

  Future<void> _showAwaitingApproval(Reservation reservation) {
    final university = reservation.spot?.university ?? spot.university;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.schedule_send_rounded, color: AppColors.teal),
        title: const Text('Request sent'),
        content: Text(
          'Your booking request ${university == null ? '' : 'for $university '}'
          'is waiting for the campus provider to approve it. '
          'You can pay from My reservations once it is approved.',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final availability = spot.totalSpaces == 0
        ? 0.0
        : (spot.availableSpaces / spot.totalSpaces).clamp(0.0, 1.0).toDouble();

    return Scaffold(
      appBar: AppBar(title: const Text('Parking details')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SpotIllustration(spot: spot),
              const SizedBox(height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spot.name,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontSize: 25),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: AppColors.secondaryText,
                              size: 17,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                spot.landmark,
                                style: const TextStyle(
                                  color: AppColors.secondaryText,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _TypeBadge(isCovered: spot.isCovered),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: _DetailMetric(
                      icon: Icons.payments_outlined,
                      label: 'PRICE',
                      value: 'Rs. ${spot.hourlyRate}/hr',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DetailMetric(
                      icon: Icons.star_rounded,
                      iconColor: AppColors.orange,
                      label: 'RATING',
                      value: '${spot.rating.toStringAsFixed(1)} / 5',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DetailMetric(
                      icon: Icons.directions_car_rounded,
                      label: 'VEHICLES',
                      value: spot.vehicleTypes,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_parking_outlined,
                          color: AppColors.teal,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Spot availability',
                            style: TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          spot.availabilityLabel,
                          style: TextStyle(
                            color: spot.availableSpaces == 0
                                ? AppColors.orange
                                : AppColors.tealDark,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: availability,
                        minHeight: 8,
                        backgroundColor: AppColors.mint,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.teal,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${spot.availableSpaces} of ${spot.totalSpaces} parking spaces are currently available.',
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.tealDark,
                      size: 18,
                    ),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Your space is held for 15 minutes while you complete payment. It is confirmed after the payment is verified.',
                        style: TextStyle(
                          color: AppColors.tealDark,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
          decoration: const BoxDecoration(
            color: AppColors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rs. ${spot.hourlyRate}',
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'per hour',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: spot.availableSpaces > 0 && !_reserving
                      ? _reserve
                      : null,
                  icon: _reserving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.local_parking_rounded, size: 19),
                  label: Text(
                    spot.availableSpaces == 0
                        ? 'Parking full'
                        : _reserving
                        ? 'Reserving...'
                        : 'Reserve parking',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpotIllustration extends StatelessWidget {
  const _SpotIllustration({required this.spot});

  final ParkingSpot spot;

  @override
  Widget build(BuildContext context) {
    final isFull = spot.availableSpaces == 0;
    return Container(
      height: 178,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.tealDark, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          Positioned(top: -84, right: -56, child: _ring(232)),
          Positioned(top: 44, right: 34, child: _ring(118)),
          Positioned(
            right: -10,
            bottom: -52,
            child: Text(
              'P',
              style: TextStyle(
                color: AppColors.white.withValues(alpha: 0.10),
                fontSize: 196,
                height: 1,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _heroChip(
                      icon: Icons.verified_rounded,
                      text: 'PARKMATE VERIFIED',
                    ),
                    const Spacer(),
                    _heroChip(
                      icon: isFull
                          ? Icons.event_busy_rounded
                          : Icons.local_parking_rounded,
                      text: isFull
                          ? 'FULL'
                          : '${spot.availableSpaces} OF ${spot.totalSpaces} FREE',
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        spot.isCovered
                            ? Icons.garage_rounded
                            : Icons.local_parking_rounded,
                        color: AppColors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PARKING SPOT',
                          style: TextStyle(
                            color: AppColors.white.withValues(alpha: 0.72),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.8,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          spot.typeLabel,
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 26,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ring(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.white.withValues(alpha: 0.08),
          width: 20,
        ),
      ),
    );
  }

  Widget _heroChip({required IconData icon, required String text}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.white, size: 13),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.isCovered});

  final bool isCovered;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isCovered ? const Color(0xFFF2EFFA) : AppColors.mint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isCovered ? 'Covered' : 'Outdoor',
        style: TextStyle(
          color: isCovered ? const Color(0xFF7966A9) : AppColors.tealDark,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ReservationOptions {
  const _ReservationOptions({required this.hours, required this.startsAt});

  final int hours;
  final DateTime startsAt;
}

class _ReservationOptionsSheet extends StatefulWidget {
  const _ReservationOptionsSheet({required this.spot});

  final ParkingSpot spot;

  @override
  State<_ReservationOptionsSheet> createState() =>
      _ReservationOptionsSheetState();
}

class _ReservationOptionsSheetState extends State<_ReservationOptionsSheet> {
  int _hours = 1;
  late DateTime _startsAt = _defaultStartTime();
  String? _error;

  DateTime _defaultStartTime() {
    final now = DateTime.now().add(const Duration(minutes: 5));
    return DateTime(now.year, now.month, now.day, now.hour, now.minute);
  }

  Future<void> _chooseStartTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startsAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
      helpText: 'Select parking date',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startsAt),
      helpText: 'Select start time',
    );
    if (time == null || !mounted) return;
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _startsAt = selected;
      _error = selected.isBefore(DateTime.now())
          ? 'Choose a time in the future.'
          : null;
    });
  }

  void _submit() {
    if (_startsAt.isBefore(DateTime.now())) {
      setState(() => _error = 'Choose a time in the future.');
      return;
    }
    Navigator.of(context)
        .pop(_ReservationOptions(hours: _hours, startsAt: _startsAt));
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.spot.hourlyRate * _hours;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          top: 18,
          bottom: 18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Reserve ${widget.spot.name}',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontSize: 23),
            ),
            const SizedBox(height: 5),
            Text(
              'Rs. ${widget.spot.hourlyRate} per hour',
              style: const TextStyle(
                color: AppColors.secondaryText,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'How many hours?',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Fewer hours',
                    onPressed: _hours > 1
                        ? () => setState(() => _hours -= 1)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Expanded(
                    child: Text(
                      '$_hours ${_hours == 1 ? 'hour' : 'hours'}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'More hours',
                    onPressed: _hours < 24
                        ? () => setState(() => _hours += 1)
                        : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Start time',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: _chooseStartTime,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      color: AppColors.teal,
                      size: 19,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        _formatStart(_startsAt),
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.secondaryText,
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFB5473F), fontSize: 12),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'Rs. $total',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submit,
                    child: const Text('Continue to payment'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatStart(DateTime date) {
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

class _DetailMetric extends StatelessWidget {
  const _DetailMetric({
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 94),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor ?? AppColors.teal, size: 19),
          const SizedBox(height: 9),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
