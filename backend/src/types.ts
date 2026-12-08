export type UserRole = 'driver' | 'provider' | 'admin';

export interface User {
  id: string;
  name: string;
  email: string;
  passwordHash: string;
  role: UserRole;
  university: string | null;
  createdAt: Date;
}

export interface PasswordResetRecord {
  email: string;
  otpHash: string;
  expiresAt: Date;
  attempts: number;
  sentAt: Date;
}

export interface PublicUser {
  id: string;
  name: string;
  email: string;
  role: UserRole;
  university: string | null;
  createdAt: Date;
}

export interface ParkingSpot {
  id: string;
  name: string;
  landmark: string;
  address: string;
  latitude: number;
  longitude: number;
  hourlyRate: number;
  totalSpaces: number;
  availableSpaces: number;
  vehicleTypes: string;
  rating: number;
  isCovered: boolean;
  ownerId: string | null;
  university: string | null;
  createdAt: Date;
}

export interface NewParkingSpot {
  name: string;
  landmark: string;
  address: string;
  latitude: number;
  longitude: number;
  hourlyRate: number;
  totalSpaces: number;
  vehicleTypes: string;
  rating: number;
  isCovered: boolean;
  ownerId: string | null;
  university: string | null;
}

export type ReservationStatus =
  | 'pending_approval'
  | 'pending_payment'
  | 'confirmed'
  | 'rejected'
  | 'cancelled'
  | 'expired'
  | 'completed';

export type PaymentStatus =
  | 'unpaid'
  | 'paid'
  | 'refund_pending'
  | 'refunded';

export interface Reservation {
  id: string;
  userId: string;
  spotId: string;
  startsAt: Date;
  endsAt: Date;
  hours: number;
  totalPrice: number;
  status: ReservationStatus;
  paymentStatus: PaymentStatus;
  rejectionReason: string | null;
  reviewedAt: Date | null;
  expiresAt: Date;
  createdAt: Date;
}

export type GatewayPaymentStatus =
  | 'pending'
  | 'succeeded'
  | 'failed'
  | 'refund_pending'
  | 'refunded';

export interface Payment {
  id: string;
  reservationId: string;
  userId: string;
  provider: string;
  tracker: string | null;
  amount: number;
  currency: string;
  status: GatewayPaymentStatus;
  checkoutUrl: string | null;
  rawPayload: Record<string, unknown> | null;
  createdAt: Date;
  updatedAt: Date;
}

export interface WebhookEventRecord {
  eventId: string;
  payload: Record<string, unknown>;
  processed: boolean;
  createdAt: Date;
}

export interface ReservationWithSpot extends Reservation {
  spot: ParkingSpot;
}

export interface PaymentWithReservation {
  payment: Payment;
  reservation: Reservation;
}

export interface AdminReservation extends ReservationWithSpot {
  userName: string;
  userEmail: string;
}

export interface AdminPayment extends Payment {
  userName: string;
  userEmail: string;
  reservationStatus: Reservation['status'];
}

export interface SettlementResult {
  payment: Payment;
  reservation: Reservation;
  requiresRefund: boolean;
}
