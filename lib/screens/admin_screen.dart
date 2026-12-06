import 'package:material_ui/material_ui.dart';

import '../models/admin_data.dart';
import '../models/parking_spot.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  List<ParkingSpot> _spots = const [];
  List<AdminUser> _users = const [];
  List<AdminBooking> _bookings = const [];
  List<AdminPayment> _payments = const [];
  AdminOverview? _overview;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        ApiClient.instance.fetchSpots(),
        ApiClient.instance.fetchAdminUsers(),
        ApiClient.instance.fetchAdminReservations(),
        ApiClient.instance.fetchAdminPayments(),
        ApiClient.instance.fetchAdminOverview(),
      ]);
      if (!mounted) return;
      setState(() {
        _spots = results[0] as List<ParkingSpot>;
        _users = results[1] as List<AdminUser>;
        _bookings = results[2] as List<AdminBooking>;
        _payments = results[3] as List<AdminPayment>;
        _overview = results[4] as AdminOverview;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load the admin console.';
        _loading = false;
      });
    }
  }

  Future<void> _openSpotForm({ParkingSpot? spot}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => AdminSpotFormScreen(spot: spot)),
    );
    if (saved == true) await _load(showSpinner: false);
  }

  Future<void> _deleteSpot(ParkingSpot spot) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete parking spot?'),
        content: Text(
          '${spot.name} will be removed. This cannot be undone, and spots '
          'with reservations cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ApiClient.instance.deleteSpot(spot.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${spot.name} deleted.')));
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _signOut() async {
    await ApiClient.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final firstName = _firstName;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const BrandMark(compact: true),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.mint,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.admin_panel_settings_rounded,
                              color: AppColors.tealDark,
                              size: 14,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'ADMIN',
                              style: TextStyle(
                                color: AppColors.tealDark,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: IconButton(
                          tooltip: 'Refresh',
                          onPressed: _loading ? null : _load,
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: AppColors.secondaryText,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: IconButton(
                          tooltip: 'Sign out',
                          onPressed: _signOut,
                          icon: const Icon(
                            Icons.logout_rounded,
                            color: AppColors.secondaryText,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Text(
                    'Hello, $firstName 👋',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontSize: 29),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Everything happening across ParkMate today.',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tabs: const [
                Tab(text: 'Overview'),
                Tab(text: 'Spots'),
                Tab(text: 'Bookings'),
                Tab(text: 'Payments'),
                Tab(text: 'Users'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _AdminError(message: _error!, onRetry: _load)
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _OverviewTab(
                          overview: _overview!,
                          bookings: _bookings,
                          onRefresh: _load,
                        ),
                        _SpotsTab(
                          spots: _spots,
                          onAdd: () => _openSpotForm(),
                          onEdit: (spot) => _openSpotForm(spot: spot),
                          onDelete: _deleteSpot,
                          onRefresh: _load,
                        ),
                        _BookingsTab(bookings: _bookings, onRefresh: _load),
                        _PaymentsTab(payments: _payments, onRefresh: _load),
                        _UsersTab(users: _users, onRefresh: _load),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String get _firstName {
    final parts = (ApiClient.instance.currentUser?.name ?? 'Admin')
        .trim()
        .split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'Admin' : parts.first;
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.overview,
    required this.bookings,
    required this.onRefresh,
  });

  final AdminOverview overview;
  final List<AdminBooking> bookings;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final latest = bookings.take(3).toList();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.teal,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VERIFIED REVENUE',
                  style: TextStyle(
                    color: AppColors.mint,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatMoney(overview.revenueMinor, overview.currency),
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${overview.succeededPayments} of '
                  '${overview.totalPayments} payments succeeded',
                  style: const TextStyle(color: AppColors.mint, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.event_available_rounded,
                  label: 'Active bookings',
                  value: '${overview.activeReservations}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.receipt_long_rounded,
                  label: 'Total bookings',
                  value: '${overview.totalReservations}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.people_alt_rounded,
                  label: 'Registered users',
                  value: '${overview.totalUsers}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.local_parking_rounded,
                  label: 'Parking spots',
                  value: '${overview.totalSpots}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          const Text(
            'Latest bookings',
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          if (latest.isEmpty)
            const _EmptyState(message: 'No bookings yet.')
          else
            ...latest.map(
              (booking) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BookingCard(booking: booking),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpotsTab extends StatelessWidget {
  const _SpotsTab({
    required this.spots,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onRefresh,
  });

  final List<ParkingSpot> spots;
  final VoidCallback onAdd;
  final ValueChanged<ParkingSpot> onEdit;
  final ValueChanged<ParkingSpot> onDelete;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: spots.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Parking spots',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add spot'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${spots.length} locations visible to drivers',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final spot = spots[index - 1];
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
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
                    spot.isCovered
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
                        spot.name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${spot.landmark} · ${spot.address}',
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _StatusChip(
                            label: 'Rs. ${spot.hourlyRate}/hr',
                            color: AppColors.tealDark,
                          ),
                          _StatusChip(
                            label:
                                '${spot.availableSpaces}/${spot.totalSpaces} free',
                            color: spot.availableSpaces == 0
                                ? AppColors.orange
                                : AppColors.teal,
                          ),
                          _StatusChip(
                            label: spot.typeLabel,
                            color: AppColors.secondaryText,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    IconButton(
                      tooltip: 'Edit spot',
                      onPressed: () => onEdit(spot),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.tealDark,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete spot',
                      onPressed: () => onDelete(spot),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.orange,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BookingsTab extends StatelessWidget {
  const _BookingsTab({required this.bookings, required this.onRefresh});

  final List<AdminBooking> bookings;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: bookings.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'All bookings',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${bookings.length} reservations from every driver',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          return _BookingCard(booking: bookings[index - 1], detailed: true);
        },
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, this.detailed = false});

  final AdminBooking booking;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final reservation = booking.reservation;
    final spot = reservation.spot;
    final color = reservationStatusColor(reservation.status);

    return Container(
      padding: const EdgeInsets.all(16),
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
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_parking_rounded,
                  color: AppColors.tealDark,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spot?.name ?? 'Parking spot',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${booking.userName} · ${booking.userEmail}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusChip(label: reservation.statusLabel, color: color),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _MetaText(
                icon: Icons.schedule_rounded,
                text: formatDate(reservation.startsAt),
              ),
              _MetaText(
                icon: Icons.timelapse_rounded,
                text: '${reservation.hours} hr',
              ),
              _MetaText(
                icon: Icons.payments_outlined,
                text: 'Rs. ${reservation.totalPrice}',
              ),
              if (detailed)
                _MetaText(
                  icon: Icons.credit_card_rounded,
                  text: reservation.paymentLabel,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentsTab extends StatelessWidget {
  const _PaymentsTab({required this.payments, required this.onRefresh});

  final List<AdminPayment> payments;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final paid = payments.where((payment) => payment.status == 'succeeded');
    final revenue = paid.fold<int>(
      0,
      (sum, payment) => sum + payment.amountMinor,
    );
    final currency = payments.isEmpty ? 'PKR' : payments.first.currency;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: payments.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Payments',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${payments.length} attempts · '
                  '${formatMoney(revenue, currency)} collected',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final payment = payments[index - 1];
          final color = paymentStatusColor(payment.status);
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            payment.userName,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            payment.userEmail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatMoney(payment.amountMinor, payment.currency),
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _StatusChip(label: payment.statusLabel, color: color),
                    _StatusChip(
                      label: payment.reservationLabel,
                      color: AppColors.secondaryText,
                    ),
                    _StatusChip(
                      label: payment.provider,
                      color: AppColors.tealDark,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _MetaText(
                  icon: Icons.schedule_rounded,
                  text: formatDate(payment.createdAt),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UsersTab extends StatelessWidget {
  const _UsersTab({required this.users, required this.onRefresh});

  final List<AdminUser> users;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: users.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Users',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${users.length} registered accounts',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final user = users[index - 1];
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.mint,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    initials(user.name),
                    style: const TextStyle(
                      color: AppColors.tealDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Joined ${formatDate(user.createdAt)}',
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusChip(
                  label: user.isAdmin ? 'Admin' : 'Driver',
                  color: user.isAdmin
                      ? AppColors.tealDark
                      : AppColors.secondaryText,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class AdminSpotFormScreen extends StatefulWidget {
  const AdminSpotFormScreen({super.key, this.spot});

  final ParkingSpot? spot;

  @override
  State<AdminSpotFormScreen> createState() => _AdminSpotFormScreenState();
}

class _AdminSpotFormScreenState extends State<AdminSpotFormScreen> {
  static const _vehicleOptions = ['Car', 'Bike', 'Van', 'Truck'];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _landmark;
  late final TextEditingController _address;
  late final TextEditingController _latitude;
  late final TextEditingController _longitude;
  late final TextEditingController _hourlyRate;
  late final TextEditingController _totalSpaces;
  late final TextEditingController _rating;
  late bool _isCovered;
  late final Set<String> _vehicleTypes;
  String? _vehicleError;
  bool _saving = false;

  bool get _editing => widget.spot != null;

  @override
  void initState() {
    super.initState();
    final spot = widget.spot;
    _name = TextEditingController(text: spot?.name ?? '');
    _landmark = TextEditingController(text: spot?.landmark ?? '');
    _address = TextEditingController(text: spot?.address ?? '');
    _latitude = TextEditingController(
      text: spot == null ? '' : spot.latitude.toString(),
    );
    _longitude = TextEditingController(
      text: spot == null ? '' : spot.longitude.toString(),
    );
    _hourlyRate = TextEditingController(
      text: spot == null ? '' : '${spot.hourlyRate}',
    );
    _totalSpaces = TextEditingController(
      text: spot == null ? '' : '${spot.totalSpaces}',
    );
    _rating = TextEditingController(text: spot == null ? '' : '${spot.rating}');
    _isCovered = spot?.isCovered ?? false;
    _vehicleTypes = {
      ...(spot?.vehicleList ?? const ['Car']),
    };
  }

  @override
  void dispose() {
    _name.dispose();
    _landmark.dispose();
    _address.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _hourlyRate.dispose();
    _totalSpaces.dispose();
    _rating.dispose();
    super.dispose();
  }

  String get _vehicleTypesValue {
    final ordered = _vehicleOptions.where(_vehicleTypes.contains).toList();
    ordered.addAll(
      _vehicleTypes.where((type) => !_vehicleOptions.contains(type)),
    );
    return ordered.join(', ');
  }

  Future<void> _save() async {
    if (_vehicleTypes.isEmpty) {
      setState(() => _vehicleError = 'Select at least one vehicle type.');
      return;
    }
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final draft = ParkingSpotDraft(
      name: _name.text.trim(),
      landmark: _landmark.text.trim(),
      address: _address.text.trim(),
      latitude: double.parse(_latitude.text.trim()),
      longitude: double.parse(_longitude.text.trim()),
      hourlyRate: int.parse(_hourlyRate.text.trim()),
      totalSpaces: int.parse(_totalSpaces.text.trim()),
      rating: double.parse(_rating.text.trim()),
      isCovered: _isCovered,
      vehicleTypes: _vehicleTypesValue,
    );
    try {
      if (_editing) {
        await ApiClient.instance.updateSpot(widget.spot!.id, draft);
      } else {
        await ApiClient.instance.createSpot(draft);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save this parking spot.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit parking spot' : 'Add parking spot'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
            children: [
              const _SectionLabel('Basic details'),
              _formField(
                label: 'Name',
                controller: _name,
                hint: 'e.g. Riphah Parking Lot',
                validator: (value) => _required(value, 'Name'),
              ),
              _formField(
                label: 'Landmark',
                controller: _landmark,
                hint: 'e.g. Riphah International University',
                validator: (value) => _required(value, 'Landmark'),
              ),
              _formField(
                label: 'Address',
                controller: _address,
                hint: 'e.g. I-14, Islamabad',
                validator: (value) => _required(value, 'Address'),
              ),
              const SizedBox(height: 10),
              const _SectionLabel('Location'),
              Row(
                children: [
                  Expanded(
                    child: _formField(
                      label: 'Latitude',
                      controller: _latitude,
                      hint: '33.6844',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      validator: (value) =>
                          _number(value, label: 'Latitude', min: -90, max: 90),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _formField(
                      label: 'Longitude',
                      controller: _longitude,
                      hint: '73.0479',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      validator: (value) => _number(
                        value,
                        label: 'Longitude',
                        min: -180,
                        max: 180,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const _SectionLabel('Pricing and capacity'),
              Row(
                children: [
                  Expanded(
                    child: _formField(
                      label: 'Hourly rate (Rs.)',
                      controller: _hourlyRate,
                      hint: '50',
                      keyboardType: TextInputType.number,
                      validator: (value) => _number(
                        value,
                        label: 'Hourly rate',
                        min: 1,
                        max: 1000000,
                        integer: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _formField(
                      label: 'Total spaces',
                      controller: _totalSpaces,
                      hint: '20',
                      keyboardType: TextInputType.number,
                      validator: (value) => _number(
                        value,
                        label: 'Total spaces',
                        min: 1,
                        max: 10000,
                        integer: true,
                      ),
                    ),
                  ),
                ],
              ),
              _formField(
                label: 'Rating (0-5)',
                controller: _rating,
                hint: '4.5',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) =>
                    _number(value, label: 'Rating', min: 0, max: 5),
              ),
              const SizedBox(height: 2),
              const _SectionLabel('Vehicles served'),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Select every vehicle type this spot can host.',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 12,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in _vehicleOptions) _vehicleChip(type),
                ],
              ),
              if (_vehicleError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _vehicleError!,
                    style: const TextStyle(
                      color: Color(0xFFB5473F),
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Covered parking',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Drivers will see this spot as covered.',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 12,
                  ),
                ),
                value: _isCovered,
                onChanged: (value) => setState(() => _isCovered = value),
              ),
              const SizedBox(height: 14),
              if (_editing)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Total spaces cannot be set below the number currently '
                    'held by active reservations.',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 12,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.white,
                        ),
                      )
                    : Text(_editing ? 'Save changes' : 'Create parking spot'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vehicleChip(String type) {
    final selected = _vehicleTypes.contains(type);
    return FilterChip(
      label: Text(type),
      selected: selected,
      showCheckmark: false,
      onSelected: (value) => setState(() {
        if (value) {
          _vehicleTypes.add(type);
        } else {
          _vehicleTypes.remove(type);
        }
        _vehicleError = null;
      }),
      backgroundColor: AppColors.white,
      selectedColor: AppColors.teal,
      labelStyle: TextStyle(
        color: selected ? AppColors.white : AppColors.ink,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(color: selected ? AppColors.teal : AppColors.border),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _formField({
    required String label,
    required TextEditingController controller,
    String? hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        validator: validator,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  String? _required(String? value, String label) {
    return (value ?? '').trim().length < 2
        ? '$label must be at least 2 characters'
        : null;
  }

  String? _number(
    String? value, {
    required String label,
    required double min,
    required double max,
    bool integer = false,
  }) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null) return 'Enter a valid $label';
    if (integer && parsed != parsed.roundToDouble()) {
      return '$label must be a whole number';
    }
    if (parsed < min || parsed > max) {
      return '$label must be between ${_trimNumber(min)} and '
          '${_trimNumber(max)}';
    }
    return null;
  }

  String _trimNumber(double value) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.tealDark, size: 22),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.tealDark),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            color: AppColors.secondaryText,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.secondaryText,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.secondaryText, fontSize: 13),
      ),
    );
  }
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message, required this.onRetry});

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
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

String formatMoney(int minorUnits, String currency) {
  final amount = minorUnits / 100;
  final text = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  return currency.toUpperCase() == 'PKR'
      ? 'Rs. $text'
      : '$text ${currency.toUpperCase()}';
}

String formatDate(DateTime value) {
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
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '${local.day} ${months[local.month - 1]} ${local.year}, '
      '$hour:$minute $period';
}

String initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  if (parts.isEmpty) return '?';
  final letters = parts.take(2).map((part) => part[0].toUpperCase()).join();
  return letters;
}

Color reservationStatusColor(String status) {
  return switch (status) {
    'confirmed' => AppColors.tealDark,
    'pending_payment' => AppColors.orange,
    'cancelled' || 'expired' => AppColors.secondaryText,
    'completed' => AppColors.teal,
    _ => AppColors.tealDark,
  };
}

Color paymentStatusColor(String status) {
  return switch (status) {
    'succeeded' => AppColors.tealDark,
    'pending' => AppColors.orange,
    'failed' => AppColors.orange,
    'refund_pending' || 'refunded' => AppColors.secondaryText,
    _ => AppColors.secondaryText,
  };
}
