import 'parking_spot.dart';

class Reservation {
  const Reservation({
    required this.id,
    required this.spotId,
    required this.startsAt,
    required this.endsAt,
    required this.hours,
    required this.totalPrice,
    required this.status,
    required this.paymentStatus,
    required this.expiresAt,
    required this.createdAt,
    this.rejectionReason,
    this.spot,
  });

  final String id;
  final String spotId;
  final DateTime startsAt;
  final DateTime endsAt;
  final int hours;
  final int totalPrice;
  final String status;
  final String paymentStatus;
  final DateTime expiresAt;
  final DateTime createdAt;
  final String? rejectionReason;
  final ParkingSpot? spot;

  bool get isPendingApproval => status == 'pending_approval';
  bool get isPendingPayment => status == 'pending_payment';
  bool get isConfirmed => status == 'confirmed';
  bool get isRejected => status == 'rejected';

  String get statusLabel {
    return switch (status) {
      'pending_approval' => 'Awaiting approval',
      'pending_payment' => 'Payment pending',
      'confirmed' => 'Confirmed',
      'rejected' => 'Declined',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      'completed' => 'Completed',
      _ => status,
    };
  }

  String get paymentLabel {
    return switch (paymentStatus) {
      'paid' => 'Paid',
      'unpaid' => 'Unpaid',
      'refund_pending' => 'Refund pending',
      'refunded' => 'Refunded',
      _ => paymentStatus,
    };
  }

  factory Reservation.fromJson(Map<String, dynamic> json) {
    final spotJson = json['spot'];
    return Reservation(
      id: json['id'] as String,
      spotId: json['spotId'] as String,
      startsAt: DateTime.parse(json['startsAt'] as String).toLocal(),
      endsAt: DateTime.parse(json['endsAt'] as String).toLocal(),
      hours: (json['hours'] as num?)?.round() ?? 0,
      totalPrice: (json['totalPrice'] as num?)?.round() ?? 0,
      status: json['status'] as String? ?? 'pending_payment',
      paymentStatus: json['paymentStatus'] as String? ?? 'unpaid',
      expiresAt: DateTime.parse(json['expiresAt'] as String).toLocal(),
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      rejectionReason: json['rejectionReason'] as String?,
      spot: spotJson is Map<String, dynamic>
          ? ParkingSpot.fromJson(spotJson)
          : null,
    );
  }

  Reservation withSpot(ParkingSpot value) {
    return Reservation(
      id: id,
      spotId: spotId,
      startsAt: startsAt,
      endsAt: endsAt,
      hours: hours,
      totalPrice: totalPrice,
      status: status,
      paymentStatus: paymentStatus,
      expiresAt: expiresAt,
      createdAt: createdAt,
      rejectionReason: rejectionReason,
      spot: value,
    );
  }
}
