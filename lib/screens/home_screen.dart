import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../models/parking_spot.dart';
import '../services/api_client.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import 'parking_spot_details_screen.dart';
import 'reservation_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.userName});

  final String userName;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  List<ParkingSpot> _spots = const [];
  bool _loading = true;
  bool _spotsLoading = false;
  bool _badgeLoading = false;
  int _reservationBadge = 0;
  Timer? _pollTimer;
  String? _error;
  String _selectedFilter = 'All';

  static const _filters = ['All', 'Covered', 'Outdoor', 'Under Rs 60'];

  @override
  void initState() {
    super.initState();
    final cached = ApiClient.instance.cachedSpots;
    if (cached != null && cached.isNotEmpty) {
      _spots = cached;
      _loading = false;
    }
    _loadSpots(silent: _spots.isNotEmpty);
    _loadBadges();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _autoRefresh();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _autoRefresh() async {
    if (_spotsLoading) return;
    await _loadSpots(silent: true);
    if (mounted) await _loadBadges();
  }

  Future<void> _loadBadges() async {
    if (_badgeLoading) return;
    _badgeLoading = true;
    try {
      final badges = await ApiClient.instance.fetchBadges();
      if (!mounted) return;
      setState(() => _reservationBadge = badges['reservations'] ?? 0);
    } catch (_) {
      // Keep the last known count when the silent check fails.
    } finally {
      _badgeLoading = false;
    }
  }

  Future<void> _markSeen(String section) async {
    try {
      await ApiClient.instance.markSectionSeen(section);
    } catch (_) {
      // A failed mark just means the badge may linger; the next open clears it.
    }
  }

  Future<void> _loadSpots({bool silent = false}) async {
    if (_spotsLoading) return;
    _spotsLoading = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final spots = await ApiClient.instance.fetchSpots();
      if (!mounted) return;
      setState(() {
        _spots = spots;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      if (silent) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent) return;
      setState(() {
        _error = 'Could not load parking spots.';
        _loading = false;
      });
    } finally {
      _spotsLoading = false;
    }
  }

  List<ParkingSpot> get _visibleSpots {
    final query = _searchController.text.trim().toLowerCase();

    return _spots.where((spot) {
      final matchesSearch =
          query.isEmpty ||
          spot.name.toLowerCase().contains(query) ||
          spot.landmark.toLowerCase().contains(query);
      final matchesFilter = switch (_selectedFilter) {
        'Covered' => spot.isCovered,
        'Outdoor' => !spot.isCovered,
        'Under Rs 60' => spot.hourlyRate < 60,
        _ => true,
      };
      return matchesSearch && matchesFilter;
    }).toList();
  }

  String get _firstName {
    final parts = widget.userName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'Driver' : parts.first;
  }

  Future<void> _showSpotDetails(ParkingSpot spot) async {
    final didReserve = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ParkingSpotDetailsScreen(spot: spot),
      ),
    );
    if (!mounted) return;
    await _loadSpots(silent: true);
    if (!mounted) return;
    if (didReserve == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Reservation created. Check My reservations for updates.',
          ),
        ),
      );
    }
  }

  Future<void> _openReservations() async {
    setState(() => _reservationBadge = 0);
    await _markSeen('reservations');
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ReservationScreen()),
    );
    if (!mounted) return;
    await _loadSpots(silent: true);
    if (mounted) await _loadBadges();
  }

  Future<void> _signOut() async {
    await PushService.instance.unregister();
    await ApiClient.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final spots = _visibleSpots;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        body: Column(
          children: [
            _HomeHero(
              userName: _firstName,
              onReservations: _openReservations,
              onSignOut: _signOut,
              reservationBadge: _reservationBadge,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadSpots,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SearchPanel(
                              controller: _searchController,
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 18),
                            const _LiveDataBanner(),
                            const SizedBox(height: 28),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Nearby parking',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(fontSize: 20),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'Compare price, rating and availability',
                                        style: TextStyle(
                                          color: AppColors.secondaryText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${spots.length} spots',
                                  style: const TextStyle(
                                    color: AppColors.tealDark,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 15),
                            SizedBox(
                              height: 39,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _filters.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final filter = _filters[index];
                                  final selected = filter == _selectedFilter;
                                  return ChoiceChip(
                                    label: Text(filter),
                                    selected: selected,
                                    onSelected: (_) => setState(
                                      () => _selectedFilter = filter,
                                    ),
                                    showCheckmark: false,
                                    labelStyle: TextStyle(
                                      color: selected
                                          ? AppColors.white
                                          : AppColors.secondaryText,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    backgroundColor: AppColors.white,
                                    selectedColor: AppColors.teal,
                                    side: BorderSide(
                                      color: selected
                                          ? AppColors.teal
                                          : AppColors.border,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
                    if (_loading && _spots.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 70),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else if (_error != null && _spots.isEmpty)
                      SliverToBoxAdapter(
                        child: _LoadError(
                          message: _error!,
                          onRetry: _loadSpots,
                        ),
                      )
                    else if (spots.isEmpty)
                      const SliverToBoxAdapter(child: _EmptyResults())
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                        sliver: SliverList.separated(
                          itemCount: spots.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 13),
                          itemBuilder: (context, index) => _ParkingCard(
                            spot: spots[index],
                            onTap: () => _showSpotDetails(spots[index]),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHero extends StatelessWidget {
  const _HomeHero({
    required this.userName,
    required this.onReservations,
    required this.onSignOut,
    required this.reservationBadge,
  });

  final String userName;
  final VoidCallback onReservations;
  final VoidCallback onSignOut;
  final int reservationBadge;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.tealDark, AppColors.teal],
          ),
        ),
        child: Stack(
          children: [
            Positioned(right: -70, top: -90, child: _ring(236)),
            Positioned(left: -60, bottom: -110, child: _ring(180)),
            Positioned(
              right: -8,
              bottom: -46,
              child: Text(
                'P',
                style: TextStyle(
                  fontSize: 190,
                  fontWeight: FontWeight.w900,
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(22, topInset + 14, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.local_parking_rounded,
                          color: AppColors.teal,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'PARKMATE',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'SMART PARKING FINDER',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.68),
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Material(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: onReservations,
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      alignment: Alignment.center,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Text(
                                        'R',
                                        style: TextStyle(
                                          color: AppColors.tealDark,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    const Text(
                                      'Reservations',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (reservationBadge > 0)
                            Positioned(
                              top: -7,
                              right: -7,
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 18),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE5484D),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: AppColors.tealDark,
                                    width: 1.5,
                                  ),
                                ),
                                child: Text(
                                  reservationBadge > 99 ? '99+' : '$reservationBadge',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    height: 1.2,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: onSignOut,
                          borderRadius: BorderRadius.circular(12),
                          child: const SizedBox(
                            width: 38,
                            height: 38,
                            child: Icon(
                              Icons.logout_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Hello, $userName 👋',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Find a parking spot that fits your day.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
    );
  }
}

class _SearchPanel extends StatelessWidget {
  const _SearchPanel({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080E443E),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.location_on_outlined, color: AppColors.teal, size: 18),
              SizedBox(width: 6),
              Text(
                'YOUR DESTINATION',
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search a place or parking name',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveDataBanner extends StatelessWidget {
  const _LiveDataBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.tealDark,
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [AppColors.tealDark, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'LIVE PARKING',
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 9,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Parking options,\nat a glance.',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Live availability and prices from ParkMate',
                  style: TextStyle(
                    color: AppColors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Icon(
              Icons.local_parking_rounded,
              size: 43,
              color: AppColors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ParkingCard extends StatelessWidget {
  const _ParkingCard({required this.spot, required this.onTap});

  final ParkingSpot spot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final availabilityColor = spot.availableSpaces > 8
        ? AppColors.tealDark
        : AppColors.orange;

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: spot.isCovered
                          ? const Color(0xFFF2EFFA)
                          : AppColors.mint,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      spot.isCovered
                          ? Icons.garage_outlined
                          : Icons.local_parking_rounded,
                      color: spot.isCovered
                          ? const Color(0xFF7966A9)
                          : AppColors.teal,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spot.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          spot.landmark,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Row(
                          children: [
                            _MetaLabel(
                              icon: Icons.star_rounded,
                              text: spot.rating.toStringAsFixed(1),
                              color: AppColors.orange,
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: _MetaLabel(
                                icon: Icons.directions_car_rounded,
                                text: spot.vehicleTypes,
                                color: AppColors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 13),
                child: Divider(height: 1, color: AppColors.border),
              ),
              Row(
                children: [
                  Text(
                    'Rs. ${spot.hourlyRate}',
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    '/ hour',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 11,
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.circle, size: 8, color: availabilityColor),
                  const SizedBox(width: 5),
                  Text(
                    spot.availabilityLabel,
                    style: TextStyle(
                      color: availabilityColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.secondaryText,
                    size: 17,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaLabel extends StatelessWidget {
  const _MetaLabel({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 60),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.mint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.teal,
              size: 29,
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            'Could not load parking',
            style: TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 13,
              height: 1.45,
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
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 60),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.mint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              color: AppColors.teal,
              size: 29,
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            'No parking spots found',
            style: TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Try another search or choose a different filter.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
