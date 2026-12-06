import type { AdminPayment, Payment, User } from './types.js';

export function publicPayment(payment: Payment) {
  return {
    id: payment.id,
    reservationId: payment.reservationId,
    amount: payment.amount,
    currency: payment.currency,
    status: payment.status,
    checkoutUrl: payment.checkoutUrl,
    createdAt: payment.createdAt,
    updatedAt: payment.updatedAt,
  };
}

export function publicUser(user: User) {
  const { passwordHash: _passwordHash, ...rest } = user;
  return rest;
}

export function adminPayment(payment: AdminPayment) {
  return {
    id: payment.id,
    reservationId: payment.reservationId,
    userId: payment.userId,
    userName: payment.userName,
    userEmail: payment.userEmail,
    provider: payment.provider,
    amount: payment.amount,
    currency: payment.currency,
    status: payment.status,
    reservationStatus: payment.reservationStatus,
    createdAt: payment.createdAt,
    updatedAt: payment.updatedAt,
  };
}
