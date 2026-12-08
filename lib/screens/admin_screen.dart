import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/admin_data.dart';
import '../models/parking_spot.dart';
import '../models/university.dart';
import '../services/api_client.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key});

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  List<ParkingSpot> _spots = const [];
  List<AdminUser> _users = const [];
  List<AdminUser> _providers = const [];
  List<AdminBooking> _bookings = const [];
  List<AdminPayment> _payments = const [];
  AdminOverview? _overview;
  bool _loading = true;
  bool _refreshing = false;
  int _requestsBadge = 0;
  int _usersBadge = 0;
  String? _error;
  Timer? _pollTimer;

  bool get _isProvider => ApiClient.instance.currentUser?.role == 'provider';

  String? get _providerUniversity => ApiClient.instance.currentUser?.university;

  int get _badgeTabIndex => _isProvider ? 1 : 4;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isProvider ? 5 : 6, vsync: this);
    _tabController.addListener(_onTabChanged);
    _load();
    _loadBadges();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _autoRefresh();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _autoRefresh() async {
    await _load(showSpinner: false);
    if (mounted) await _loadBadges();
  }

  Future<void> _loadBadges() async {
    try {
      final badges = await ApiClient.instance.fetchBadges();
      if (!mounted) return;
      setState(() {
        if (_isProvider) {
          _requestsBadge = badges['requests'] ?? 0;
        } else {
          _usersBadge = badges['users'] ?? 0;
        }
      });
      _onTabChanged();
    } catch (_) {
      // Keep the last known count when the silent check fails.
    }
  }

  void _onTabChanged() {
    if (_tabController.index != _badgeTabIndex) return;
    if (_isProvider) {
      if (_requestsBadge != 0) setState(() => _requestsBadge = 0);
      _markSeen('requests');
    } else {
      if (_usersBadge != 0) setState(() => _usersBadge = 0);
      _markSeen('users');
    }
  }

  void _markSeen(String section) {
    unawaited(
      ApiClient.instance.markSectionSeen(section).catchError((_) {}),
    );
  }

  Tab _tabLabel(String label, int count) {
    if (count <= 0) return Tab(text: label);
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 6),
          Container(
            constraints: const BoxConstraints(minWidth: 16),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE5484D),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              count > 99 ? '99+' : '$count',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                height: 1.3,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      if (_isProvider) {
        final results = await Future.wait<dynamic>([
          ApiClient.instance.fetchProviderSpots(),
          ApiClient.instance.fetchProviderReservations(),
          ApiClient.instance.fetchProviderPayments(),
          ApiClient.instance.fetchProviderSummary(),
        ]);
        if (!mounted) return;
        setState(() {
          _spots = results[0] as List<ParkingSpot>;
          _bookings = results[1] as List<AdminBooking>;
          _payments = results[2] as List<AdminPayment>;
          _overview = results[3] as AdminOverview;
          _loading = false;
          _error = null;
        });
        return;
      }
      final results = await Future.wait<dynamic>([
        ApiClient.instance.fetchSpots(),
        ApiClient.instance.fetchAdminUsers(),
        ApiClient.instance.fetchAdminReservations(),
        ApiClient.instance.fetchAdminPayments(),
        ApiClient.instance.fetchAdminOverview(),
        ApiClient.instance.fetchAdminProviders(),
      ]);
      if (!mounted) return;
      setState(() {
        _spots = results[0] as List<ParkingSpot>;
        _users = results[1] as List<AdminUser>;
        _bookings = results[2] as List<AdminBooking>;
        _payments = results[3] as List<AdminPayment>;
        _overview = results[4] as AdminOverview;
        _providers = results[5] as List<AdminUser>;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || !showSpinner) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || !showSpinner) return;
      setState(() {
        _error = 'Could not load the admin console.';
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _openSpotForm({ParkingSpot? spot}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdminSpotFormScreen(
          spot: spot,
          providerUniversity: _providerUniversity,
        ),
      ),
    );
    if (saved == true) await _load(showSpinner: false);
  }

  Future<void> _openProviderForm() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ProviderFormScreen()),
    );
    if (created == true) await _load(showSpinner: false);
  }

  Future<void> _approve(AdminBooking booking) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Approve this request?'),
        content: Text(
          '${booking.userName} will be able to pay for '
          '${booking.reservation.spot?.name ?? 'this parking spot'} '
          'once you approve.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ApiClient.instance.approveReservation(booking.reservation.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request approved. The driver can now pay.'),
        ),
      );
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _reject(AdminBooking booking) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Decline this request?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tell the driver why this request is being declined. '
                  'The reason is shown in their app.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: 'e.g. Campus is closed for an event.',
                    errorText: error,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Back'),
              ),
              FilledButton(
                onPressed: () {
                  final text = controller.text.trim();
                  if (text.length < 3) {
                    setDialogState(
                      () => error = 'Add a short reason for the driver.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(text);
                },
                child: const Text('Decline'),
              ),
            ],
          ),
        );
      },
    );
    if (reason == null || !mounted) return;
    try {
      await ApiClient.instance.rejectReservation(
        booking.reservation.id,
        reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request declined and the space released.'),
        ),
      );
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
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

  Future<void> _deleteUser(AdminUser user) async {
    final detail = user.role == 'provider'
        ? 'Their parking spots must be deleted or reassigned first.'
        : 'Their bookings and payment history are removed too.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${user.name}?'),
        content: Text(
          '${user.email} will no longer be able to sign in. '
          'This cannot be undone. $detail',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep account'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB5473F),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ApiClient.instance.deleteAdminUser(user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${user.name} deleted.')));
      await _load(showSpinner: false);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _signOut() async {
    await PushService.instance.unregister();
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isProvider
                                  ? Icons.storefront_rounded
                                  : Icons.admin_panel_settings_rounded,
                              color: AppColors.tealDark,
                              size: 14,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _isProvider ? 'PROVIDER' : 'ADMIN',
                              style: const TextStyle(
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
                  Text(
                    _isProvider
                        ? 'Requests and bookings for ${_providerUniversity ?? 'your campus'}.'
                        : 'Everything happening across ParkMate today.',
                    style: const TextStyle(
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
              tabs: [
                const Tab(text: 'Overview'),
                if (_isProvider) _tabLabel('Requests', _requestsBadge),
                const Tab(text: 'Spots'),
                const Tab(text: 'Bookings'),
                const Tab(text: 'Payments'),
                if (!_isProvider) _tabLabel('Users', _usersBadge),
                if (!_isProvider) const Tab(text: 'Providers'),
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
                          isProvider: _isProvider,
                          onApprove: _approve,
                          onReject: _reject,
                        ),
                        if (_isProvider)
                          _RequestsTab(
                            bookings: _bookings,
                            onApprove: _approve,
                            onReject: _reject,
                            onRefresh: _load,
                          ),
                        _SpotsTab(
                          spots: _spots,
                          onAdd: () => _openSpotForm(),
                          onEdit: (spot) => _openSpotForm(spot: spot),
                          onDelete: _deleteSpot,
                          onRefresh: _load,
                          providerUniversity: _providerUniversity,
                        ),
                        _BookingsTab(
                          bookings: _bookings,
                          onRefresh: _load,
                          scopeLabel: _providerUniversity,
                        ),
                        _PaymentsTab(payments: _payments, onRefresh: _load),
                        if (!_isProvider)
                          _UsersTab(
                            users: _users,
                            onRefresh: _load,
                            onDelete: _deleteUser,
                            currentUserId: ApiClient.instance.currentUser?.id,
                          ),
                        if (!_isProvider)
                          _ProvidersTab(
                            providers: _providers,
                            onAdd: _openProviderForm,
                            onRefresh: _load,
                          ),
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
    this.isProvider = false,
    this.onApprove,
    this.onReject,
  });

  final AdminOverview overview;
  final List<AdminBooking> bookings;
  final Future<void> Function() onRefresh;
  final bool isProvider;
  final ValueChanged<AdminBooking>? onApprove;
  final ValueChanged<AdminBooking>? onReject;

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
                  icon: isProvider
                      ? Icons.hourglass_top_rounded
                      : Icons.people_alt_rounded,
                  label: isProvider ? 'Pending requests' : 'Registered users',
                  value: isProvider
                      ? '${overview.pendingApprovals}'
                      : '${overview.totalUsers}',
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
                child: _BookingCard(
                  booking: booking,
                  onApprove: onApprove == null
                      ? null
                      : booking.reservation.isPendingApproval
                      ? () => onApprove!(booking)
                      : null,
                  onReject: onReject == null
                      ? null
                      : booking.reservation.isPendingApproval
                      ? () => onReject!(booking)
                      : null,
                ),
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
    this.providerUniversity,
  });

  final List<ParkingSpot> spots;
  final VoidCallback onAdd;
  final ValueChanged<ParkingSpot> onEdit;
  final ValueChanged<ParkingSpot> onDelete;
  final Future<void> Function() onRefresh;
  final String? providerUniversity;

  @override
  Widget build(BuildContext context) {
    final isProvider = providerUniversity != null;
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
                  isProvider
                      ? '${spots.length} spots for $providerUniversity'
                      : '${spots.length} locations visible to drivers',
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
                          if (!isProvider && spot.university != null)
                            _StatusChip(
                              label: spot.university!,
                              color: AppColors.tealDark,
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

class _RequestsTab extends StatelessWidget {
  const _RequestsTab({
    required this.bookings,
    required this.onApprove,
    required this.onReject,
    required this.onRefresh,
  });

  final List<AdminBooking> bookings;
  final ValueChanged<AdminBooking> onApprove;
  final ValueChanged<AdminBooking> onReject;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final requests = bookings
        .where((booking) => booking.reservation.isPendingApproval)
        .toList();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: requests.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Booking requests',
                  style: TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  requests.isEmpty
                      ? 'Nothing waiting for your approval.'
                      : '${requests.length} awaiting your approval',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final booking = requests[index - 1];
          return _BookingCard(
            booking: booking,
            detailed: true,
            onApprove: () => onApprove(booking),
            onReject: () => onReject(booking),
          );
        },
      ),
    );
  }
}

class _ProvidersTab extends StatelessWidget {
  const _ProvidersTab({
    required this.providers,
    required this.onAdd,
    required this.onRefresh,
  });

  final List<AdminUser> providers;
  final VoidCallback onAdd;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        itemCount: providers.length + 1,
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
                        'Campus providers',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 18,
                      ),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${providers.length} accounts approving bookings',
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final provider = providers[index - 1];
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
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Center(
                    child: Text(
                      initials(provider.name),
                      style: const TextStyle(
                        color: AppColors.tealDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        provider.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                      if (provider.university != null) ...[
                        const SizedBox(height: 7),
                        _StatusChip(
                          label: provider.university!,
                          color: AppColors.tealDark,
                        ),
                      ],
                    ],
                  ),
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
  const _BookingsTab({
    required this.bookings,
    required this.onRefresh,
    this.scopeLabel,
  });

  final List<AdminBooking> bookings;
  final Future<void> Function() onRefresh;
  final String? scopeLabel;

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
                  scopeLabel == null
                      ? '${bookings.length} reservations from every driver'
                      : '${bookings.length} reservations for $scopeLabel',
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
  const _BookingCard({
    required this.booking,
    this.detailed = false,
    this.onApprove,
    this.onReject,
  });

  final AdminBooking booking;
  final bool detailed;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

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
          if (reservation.isRejected &&
              reservation.rejectionReason != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F0),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: const Color(0xFFF3C6C1)),
              ),
              child: Text(
                'Reason: ${reservation.rejectionReason}',
                style: const TextStyle(
                  color: Color(0xFF8A352F),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ),
          ],
          if (onApprove != null || onReject != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (onReject != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onReject,
                      icon: const Icon(Icons.close_rounded, size: 17),
                      label: const Text('Decline'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.orange,
                        side: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                if (onReject != null && onApprove != null)
                  const SizedBox(width: 10),
                if (onApprove != null)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onApprove,
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('Approve'),
                    ),
                  ),
              ],
            ),
          ],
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
  const _UsersTab({
    required this.users,
    required this.onRefresh,
    required this.onDelete,
    this.currentUserId,
  });

  final List<AdminUser> users;
  final Future<void> Function() onRefresh;
  final ValueChanged<AdminUser> onDelete;
  final String? currentUserId;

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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: _StatusChip(
                    label: user.roleLabel,
                    color: user.role == 'driver'
                        ? AppColors.secondaryText
                        : AppColors.tealDark,
                  ),
                ),
                if (user.role != 'admin' && user.id != currentUserId) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Delete account',
                    onPressed: () => onDelete(user),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.orange,
                      size: 20,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class AdminSpotFormScreen extends StatefulWidget {
  const AdminSpotFormScreen({super.key, this.spot, this.providerUniversity});

  final ParkingSpot? spot;
  final String? providerUniversity;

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
  late String? _university;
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
    _university = widget.providerUniversity ?? spot?.university;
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
      university: widget.providerUniversity ?? _university,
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
              const _SectionLabel('Campus'),
              if (widget.providerUniversity != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    'Bookings at this spot go to the '
                    '${widget.providerUniversity} provider.',
                    style: const TextStyle(
                      color: AppColors.tealDark,
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else ...[
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Pick a campus to send bookings to that provider, or '
                    'keep the spot public for instant booking.',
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
                    _universityChip(null, 'Public'),
                    for (final university in universities)
                      _universityChip(university, university),
                  ],
                ),
                const SizedBox(height: 12),
              ],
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

  Widget _universityChip(String? value, String label) {
    final selected = _university == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _university = value),
      backgroundColor: AppColors.white,
      selectedColor: value == null ? AppColors.secondaryText : AppColors.teal,
      labelStyle: TextStyle(
        color: selected ? AppColors.white : AppColors.ink,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(
        color: selected
            ? (value == null ? AppColors.secondaryText : AppColors.teal)
            : AppColors.border,
      ),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

class ProviderFormScreen extends StatefulWidget {
  const ProviderFormScreen({super.key});

  @override
  State<ProviderFormScreen> createState() => _ProviderFormScreenState();
}

class _ProviderFormScreenState extends State<ProviderFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _university;
  String? _universityError;
  bool _hidePassword = true;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_university == null) {
      setState(() => _universityError = 'Choose the provider campus.');
      return;
    }
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      await ApiClient.instance.createProviderAccount(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        university: _university!,
      );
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
        const SnackBar(content: Text('Could not create this provider.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add campus provider')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
            children: [
              const _SectionLabel('Provider details'),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  hintText: 'e.g. CUST Parking Office',
                ),
                validator: (value) => (value ?? '').trim().length < 2
                    ? 'Name must be at least 2 characters'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'cust.provider@parkmate.pk',
                ),
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: _hidePassword,
                decoration: InputDecoration(
                  labelText: 'Temporary password',
                  hintText: 'At least 8 characters',
                  suffixIcon: IconButton(
                    tooltip: _hidePassword ? 'Show password' : 'Hide password',
                    onPressed: () =>
                        setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                  ),
                ),
                validator: (value) => (value ?? '').length < 8
                    ? 'Use at least 8 characters'
                    : null,
              ),
              const SizedBox(height: 20),
              const _SectionLabel('Campus'),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Bookings for this campus will be sent to this provider.',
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
                  for (final university in universities)
                    ChoiceChip(
                      label: Text(university),
                      selected: _university == university,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _university = university;
                        _universityError = null;
                      }),
                      backgroundColor: AppColors.white,
                      selectedColor: AppColors.teal,
                      labelStyle: TextStyle(
                        color: _university == university
                            ? AppColors.white
                            : AppColors.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      side: BorderSide(
                        color: _university == university
                            ? AppColors.teal
                            : AppColors.border,
                      ),
                      shape: const StadiumBorder(),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
              if (_universityError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _universityError!,
                    style: const TextStyle(
                      color: Color(0xFFB5473F),
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 22),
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
                    : const Text('Create provider account'),
              ),
            ],
          ),
        ),
      ),
    );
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
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
    'pending_approval' => AppColors.orange,
    'pending_payment' => AppColors.orange,
    'rejected' => const Color(0xFFB5473F),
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
