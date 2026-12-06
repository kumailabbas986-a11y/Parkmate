import 'reservation.dart';

class AdminUser {
  const AdminUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
    this.university,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final DateTime createdAt;
  final String? university;

  bool get isAdmin => role == 'admin';
  bool get isProvider => role == 'provider';

  String get roleLabel {
    return switch (role) {
      'admin' => 'Admin',
      'provider' => university ?? 'Provider',
      _ => 'Driver',
    };
  }

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Driver',
      email: json['email'] as String? ?? '',
      role: json['role'] as String? ?? 'driver',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      university: json['university'] as String?,
    );
  }
}

class AdminBooking {
  const AdminBooking({
    required this.reservation,
    required this.userName,
    required this.userEmail,
  });

  final Reservation reservation;
  final String userName;
  final String userEmail;

  factory AdminBooking.fromJson(Map<String, dynamic> json) {
    return AdminBooking(
      reservation: Reservation.fromJson(json),
      userName: json['userName'] as String? ?? 'Unknown user',
      userEmail: json['userEmail'] as String? ?? '',
    );
  }
}

class AdminOverview {
  const AdminOverview({
    required this.totalUsers,
    required this.totalSpots,
    required this.totalReservations,
    required this.activeReservations,
    required this.pendingApprovals,
    required this.paidReservations,
    required this.totalPayments,
    required this.succeededPayments,
    required this.revenueMinor,
    required this.currency,
    this.university,
  });

  final int totalUsers;
  final int totalSpots;
  final int totalReservations;
  final int activeReservations;
  final int pendingApprovals;
  final int paidReservations;
  final int totalPayments;
  final int succeededPayments;
  final int revenueMinor;
  final String currency;
  final String? university;

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    return AdminOverview(
      totalUsers: (json['totalUsers'] as num?)?.round() ?? 0,
      totalSpots: (json['totalSpots'] as num?)?.round() ?? 0,
      totalReservations: (json['totalReservations'] as num?)?.round() ?? 0,
      activeReservations: (json['activeReservations'] as num?)?.round() ?? 0,
      pendingApprovals: (json['pendingApprovals'] as num?)?.round() ?? 0,
      paidReservations: (json['paidReservations'] as num?)?.round() ?? 0,
      totalPayments: (json['totalPayments'] as num?)?.round() ?? 0,
      succeededPayments: (json['succeededPayments'] as num?)?.round() ?? 0,
      revenueMinor: (json['revenueMinor'] as num?)?.round() ?? 0,
      currency: json['currency'] as String? ?? 'PKR',
      university: json['university'] as String?,
    );
  }
}

class AdminPayment {
  const AdminPayment({
    required this.id,
    required this.reservationId,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.provider,
    required this.amountMinor,
    required this.currency,
    required this.status,
    required this.reservationStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String reservationId;
  final String userId;
  final String userName;
  final String userEmail;
  final String provider;
  final int amountMinor;
  final String currency;
  final String status;
  final String reservationStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get statusLabel {
    return switch (status) {
      'succeeded' => 'Paid',
      'pending' => 'Pending',
      'failed' => 'Failed',
      'refund_pending' => 'Refund pending',
      'refunded' => 'Refunded',
      _ => status,
    };
  }

  String get reservationLabel {
    return switch (reservationStatus) {
      'pending_approval' => 'Awaiting approval',
      'pending_payment' => 'Payment pending',
      'confirmed' => 'Confirmed',
      'rejected' => 'Declined',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      'completed' => 'Completed',
      _ => reservationStatus,
    };
  }

  factory AdminPayment.fromJson(Map<String, dynamic> json) {
    return AdminPayment(
      id: json['id'] as String,
      reservationId: json['reservationId'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      userName: json['userName'] as String? ?? 'Unknown user',
      userEmail: json['userEmail'] as String? ?? '',
      provider: json['provider'] as String? ?? 'unknown',
      amountMinor: (json['amount'] as num?)?.round() ?? 0,
      currency: json['currency'] as String? ?? 'PKR',
      status: json['status'] as String? ?? 'pending',
      reservationStatus: json['reservationStatus'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
