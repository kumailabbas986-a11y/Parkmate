import { randomUUID } from 'node:crypto';
import { AppError, PaymentVerificationError } from '../errors.js';
import type { PaymentGateway } from '../payments/index.js';
import type { Repository } from '../store/types.js';
import type {
  Payment,
  Reservation,
  ReservationWithSpot,
  SettlementResult,
} from '../types.js';
import type { PushPayload, PushService } from './push.js';

const MAX_HOURS = 24;

export class ParkingService {
  private lastReminderSweep = 0;

  constructor(
    private readonly repo: Repository,
    private readonly gateway: PaymentGateway,
    private readonly options: {
      holdMinutes: number;
      currency: string;
      push?: PushService;
    },
  ) {}

  private notifyUser(userId: string, payload: PushPayload) {
    void this.options.push?.toUser(userId, payload);
  }

  private notifyProviders(university: string | null | undefined, payload: PushPayload) {
    const push = this.options.push;
    if (!push || !university) return;
    void (async () => {
      try {
        const providerIds = await this.repo.listProviderUserIds(university);
        await push.toUsers(providerIds, payload);
      } catch {
        // Notifications must never break the main flow.
      }
    })();
  }

  private async notifyPaymentSettled(payment: Payment, reservation: Reservation) {
    const spot = await this.repo.getSpot(reservation.spotId);
    const amount = `Rs. ${payment.amount / 100}`;
    this.notifyUser(reservation.userId, {
      title: 'Payment confirmed',
      body: `${amount} paid for ${spot?.name ?? 'your booking'}. Your spot is confirmed.`,
      data: { type: 'reservation', reservationId: reservation.id },
    });
    const driver = await this.repo.findUserById(reservation.userId);
    this.notifyProviders(spot?.university, {
      title: 'Payment received',
      body: `${driver?.name ?? 'A driver'} paid ${amount} for ${spot?.name ?? 'a booking'}.`,
      data: { type: 'payment', reservationId: reservation.id },
    });
  }

  async sendExpiryReminders(minutesBefore = 10) {
    if (!this.options.push?.enabled) return;
    const now = new Date();
    const until = new Date(now.getTime() + minutesBefore * 60 * 1000);
    const due = await this.repo.listReservationsExpiringBetween(now, until);
    for (const reservation of due) {
      await this.repo.markReminderSent(reservation.id);
      const spot = await this.repo.getSpot(reservation.spotId);
      const minutesLeft = Math.max(
        1,
        Math.round((reservation.expiresAt.getTime() - now.getTime()) / 60_000),
      );
      this.notifyUser(reservation.userId, {
        title: 'Pay to keep your spot',
        body: `${spot?.name ?? 'Your booking'}: hold expires in ${minutesLeft} min. Complete payment to confirm.`,
        data: { type: 'reservation', reservationId: reservation.id },
      });
    }
  }

  async sendExpiryRemindersThrottled() {
    if (!this.options.push?.enabled) return;
    const now = Date.now();
    if (now - this.lastReminderSweep < 60_000) return;
    this.lastReminderSweep = now;
    try {
      await this.sendExpiryReminders();
    } catch {
      // Best-effort sweep on poll traffic; failures are ignored.
    }
  }

  async createReservation(
    userId: string,
    input: { spotId: string; startsAt: Date; hours: number },
  ) {
    const now = new Date();
    if (!Number.isInteger(input.hours) || input.hours < 1 || input.hours > MAX_HOURS) {
      throw new AppError(400, `Hours must be between 1 and ${MAX_HOURS}`, 'INVALID_HOURS');
    }
    if (Number.isNaN(input.startsAt.getTime())) {
      throw new AppError(400, 'Start time is invalid', 'INVALID_START_TIME');
    }
    if (input.startsAt.getTime() < now.getTime() - 60_000) {
      throw new AppError(400, 'Start time cannot be in the past', 'START_TIME_IN_PAST');
    }
    await this.repo.expirePendingReservations(now);
    const spot = await this.repo.getSpot(input.spotId);
    if (!spot) throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    if (spot.availableSpaces <= 0) {
      throw new AppError(409, 'No parking spaces are available', 'SPOT_FULL');
    }

    const startsAt = new Date(input.startsAt);
    const endsAt = new Date(startsAt.getTime() + input.hours * 60 * 60 * 1000);
    const expiresAt = new Date(now.getTime() + this.options.holdMinutes * 60 * 1000);
    const totalPrice = spot.hourlyRate * input.hours;

    const reservation = await this.repo.createReservation({
      userId,
      spotId: input.spotId,
      startsAt,
      endsAt,
      hours: input.hours,
      totalPrice,
      expiresAt,
    });
    if (reservation.status === 'pending_approval') {
      const driver = await this.repo.findUserById(userId);
      this.notifyProviders(spot.university, {
        title: 'New booking request',
        body: `${driver?.name ?? 'A driver'} requested ${spot.name} · ${input.hours} hr · Rs. ${totalPrice}`,
        data: { type: 'request', reservationId: reservation.id },
      });
    }
    return { ...reservation, spot } satisfies ReservationWithSpot;
  }

  async listReservations(userId: string) {
    await this.repo.expirePendingReservations(new Date());
    return this.repo.listReservations(userId);
  }

  async getReservation(userId: string, reservationId: string) {
    await this.repo.expirePendingReservations(new Date());
    const reservation = await this.repo.getReservation(userId, reservationId);
    if (!reservation) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    return reservation;
  }

  async approveReservation(university: string, reservationId: string) {
    const reservation = await this.repo.getAdminReservation(reservationId);
    if (!reservation || reservation.spot.university !== university) {
      throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    }
    if (reservation.status !== 'pending_approval') {
      throw new AppError(409, `Reservation is ${reservation.status}`, 'NOT_AWAITING_APPROVAL');
    }
    const expiresAt = new Date(Date.now() + this.options.holdMinutes * 60 * 1000);
    const approved = await this.repo.approveReservation(reservationId, expiresAt);
    if (!approved) {
      throw new AppError(409, 'Reservation is no longer awaiting approval', 'NOT_AWAITING_APPROVAL');
    }
    this.notifyUser(approved.userId, {
      title: 'Booking approved',
      body: `Your booking at ${reservation.spot.name} is approved. Pay within ${this.options.holdMinutes} minutes to confirm.`,
      data: { type: 'reservation', reservationId: approved.id },
    });
    return approved;
  }

  async rejectReservation(university: string, reservationId: string, reason: string) {
    const reservation = await this.repo.getAdminReservation(reservationId);
    if (!reservation || reservation.spot.university !== university) {
      throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    }
    if (reservation.status !== 'pending_approval') {
      throw new AppError(409, `Reservation is ${reservation.status}`, 'NOT_AWAITING_APPROVAL');
    }
    const rejected = await this.repo.rejectReservation(reservationId, reason);
    if (!rejected) {
      throw new AppError(409, 'Reservation is no longer awaiting approval', 'NOT_AWAITING_APPROVAL');
    }
    this.notifyUser(rejected.userId, {
      title: 'Booking declined',
      body: `${reservation.spot.name}: ${reason}`,
      data: { type: 'reservation', reservationId: rejected.id },
    });
    return rejected;
  }

  async createCheckout(userId: string, reservationId: string) {
    await this.repo.expirePendingReservations(new Date());
    const reservation = await this.repo.getReservation(userId, reservationId);
    if (!reservation) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    if (reservation.status !== 'pending_payment') {
      throw new AppError(409, `Reservation is ${reservation.status}`, 'RESERVATION_NOT_PAYABLE');
    }
    if (reservation.expiresAt.getTime() <= Date.now()) {
      throw new AppError(409, 'This payment hold has expired', 'HOLD_EXPIRED');
    }
    const user = await this.repo.findUserById(userId);
    if (!user) throw new AppError(401, 'User account not found', 'USER_NOT_FOUND');

    let payment = await this.repo.getPaymentByReservation(reservationId);
    if (payment?.status === 'succeeded') {
      throw new AppError(409, 'This reservation is already paid', 'ALREADY_PAID');
    }
    if (payment?.status === 'refunded' || payment?.status === 'refund_pending') {
      throw new AppError(409, 'This payment is being refunded', 'PAYMENT_REFUNDED');
    }
    if (payment?.status === 'pending' && payment.checkoutUrl) {
      // Mock tracker state is in memory and disappears when the dev server restarts.
      const staleMockCheckout =
        this.gateway.provider === 'mock' &&
        payment.tracker !== null &&
        (await this.gateway.fetchStatus(payment.tracker)).state === 'TRACKER_NOT_FOUND';
      if (!staleMockCheckout) {
        return { payment, reservation, checkoutUrl: payment.checkoutUrl };
      }
    }

    const now = new Date();
    if (!payment) {
      const draft: Payment = {
        id: randomUUID(),
        reservationId,
        userId,
        provider: this.gateway.provider,
        tracker: null,
        amount: Math.round(reservation.totalPrice * 100),
        currency: this.options.currency.toUpperCase(),
        status: 'pending',
        checkoutUrl: null,
        rawPayload: null,
        createdAt: now,
        updatedAt: now,
      };
      payment = await this.repo.createOrGetPayment(draft);
    }
    if (payment.status === 'succeeded') {
      throw new AppError(409, 'This reservation is already paid', 'ALREADY_PAID');
    }
    payment.status = 'pending';
    payment.updatedAt = now;
    payment = await this.repo.savePayment(payment);

    let checkout;
    try {
      checkout = await this.gateway.createCheckout({
        payment,
        reservation,
        user,
      });
    } catch (error) {
      payment.status = 'failed';
      payment.rawPayload = {
        checkoutError: error instanceof Error ? error.message : 'Unknown payment error',
      };
      payment.updatedAt = new Date();
      await this.repo.savePayment(payment);
      throw error;
    }

    payment.tracker = checkout.tracker;
    payment.checkoutUrl = checkout.checkoutUrl;
    payment.rawPayload = checkout.providerPayload;
    payment.updatedAt = new Date();
    payment = await this.repo.savePayment(payment);
    return { payment, reservation, checkoutUrl: checkout.checkoutUrl };
  }

  async refreshPaymentStatus(userId: string, paymentId: string) {
    await this.repo.expirePendingReservations(new Date());
    let payment = await this.repo.getPayment(paymentId);
    if (!payment || payment.userId !== userId) {
      throw new AppError(404, 'Payment not found', 'PAYMENT_NOT_FOUND');
    }
    if (!payment.tracker) {
      throw new AppError(409, 'Payment checkout has not been created', 'NO_PAYMENT_TRACKER');
    }
    const status = await this.gateway.fetchStatus(payment.tracker);
    if (status.state === 'TRACKER_REFUNDED' || status.state === 'TRACKER_PARTIAL_REFUND') {
      return this.markRefunded(payment, status.payload, status.state);
    }
    if (status.success) {
      if (status.amount === null || status.currency === null) {
        throw new PaymentVerificationError('Gateway status did not include amount and currency');
      }
      const wasSettled = payment.status === 'succeeded' || payment.status === 'refunded';
      let settlement = await this.repo.settlePayment(
        payment.tracker,
        status.amount,
        status.currency,
        status.payload,
      );
      if (settlement.requiresRefund) {
        settlement = await this.initiateRefund(settlement.payment, settlement.reservation);
      } else if (
        !wasSettled &&
        settlement.payment.status === 'succeeded' &&
        settlement.reservation.status === 'confirmed'
      ) {
        await this.notifyPaymentSettled(settlement.payment, settlement.reservation);
      }
      return { ...settlement, gatewayState: status.state };
    }
    if (status.failed && payment.status === 'pending') {
      payment.status = 'failed';
      payment.rawPayload = status.payload;
      payment.updatedAt = new Date();
      payment = await this.repo.savePayment(payment);
    }
    if (payment.status === 'refund_pending') {
      const refundTracker = payment.tracker;
      if (refundTracker) {
        const found = await this.repo.findPaymentByTracker(refundTracker);
        if (found) {
          const settlement = await this.initiateRefund(found.payment, found.reservation);
          return { ...settlement, gatewayState: status.state };
        }
      }
    }
    const reservation = await this.repo.getReservation(payment.userId, payment.reservationId);
    if (!reservation) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    return { payment, reservation, requiresRefund: false, gatewayState: status.state };
  }

  async cancelReservation(
    userId: string,
    reservationId: string,
  ): Promise<{
    reservation: Reservation;
    payment?: Payment;
    refundPending: boolean;
    alreadyCancelled: boolean;
  }> {
    await this.repo.expirePendingReservations(new Date());
    const reservation = await this.repo.getReservation(userId, reservationId);
    if (!reservation) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    if (reservation.status === 'cancelled' || reservation.status === 'expired') {
      return { reservation, refundPending: false, alreadyCancelled: true };
    }
    if (reservation.status === 'completed') {
      throw new AppError(409, 'Completed reservations cannot be cancelled', 'RESERVATION_COMPLETED');
    }

    const payment = await this.repo.getPaymentByReservation(reservationId);
    const paid = reservation.paymentStatus === 'paid' || payment?.status === 'succeeded';
    const cancelled = await this.repo.cancelReservation(
      reservationId,
      paid ? 'refund_pending' : 'unpaid',
    );
    if (!cancelled) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');

    const spot = await this.repo.getSpot(cancelled.spotId);
    const driver = await this.repo.findUserById(userId);
    this.notifyProviders(spot?.university, {
      title: 'Booking cancelled',
      body: `${driver?.name ?? 'A driver'} cancelled ${spot?.name ?? 'a booking'} · ${cancelled.hours} hr. The space was released.`,
      data: { type: 'request', reservationId: cancelled.id },
    });

    if (!paid || !payment) {
      if (payment && payment.status === 'pending') {
        payment.status = 'failed';
        payment.updatedAt = new Date();
        await this.repo.savePayment(payment);
      }
      return { reservation: cancelled, refundPending: false, alreadyCancelled: false };
    }

    const result = await this.initiateRefund(payment, cancelled);
    return {
      reservation: result.reservation,
      payment: result.payment,
      refundPending: result.payment.status === 'refund_pending',
      alreadyCancelled: false,
    };
  }

  async handleWebhook(rawBody: string, signature: string | undefined) {
    const event = await this.gateway.verifyWebhook(rawBody, signature);
    if (!event.tracker) {
      throw new PaymentVerificationError('Webhook event has no payment tracker');
    }
    const stored = await this.repo.insertWebhookEvent(event.eventId, event.payload);
    if (!stored.inserted && stored.processed) return { duplicate: true };

    if (event.type === 'payment.succeeded') {
      const status = await this.gateway.fetchStatus(event.tracker);
      const amount = status.amount ?? event.amount;
      const currency = status.currency ?? event.currency;
      if (!status.success || amount === null || currency === null) {
        throw new AppError(502, 'Payment is not confirmed by the gateway yet', 'PAYMENT_NOT_SETTLED');
      }
      const existing = await this.repo.findPaymentByTracker(event.tracker);
      const wasSettled =
        existing?.payment.status === 'succeeded' || existing?.payment.status === 'refunded';
      let settlement = await this.repo.settlePayment(
        event.tracker,
        amount,
        currency,
        status.payload,
      );
      if (settlement.requiresRefund) {
        settlement = await this.initiateRefund(settlement.payment, settlement.reservation);
      } else if (
        !wasSettled &&
        settlement.payment.status === 'succeeded' &&
        settlement.reservation.status === 'confirmed'
      ) {
        await this.notifyPaymentSettled(settlement.payment, settlement.reservation);
      }
    } else if (event.type === 'payment.failed') {
      const found = await this.repo.findPaymentByTracker(event.tracker);
      if (found && found.payment.status === 'pending') {
        found.payment.status = 'failed';
        found.payment.rawPayload = event.payload;
        found.payment.updatedAt = new Date();
        await this.repo.savePayment(found.payment);
      }
    } else if (event.type === 'payment.refunded') {
      const found = await this.repo.findPaymentByTracker(event.tracker);
      if (found) {
        const fullyRefunded =
          event.refundAmount !== null && event.refundAmount >= found.payment.amount;
        if (fullyRefunded) {
          await this.markRefunded(
            found.payment,
            event.payload,
            String((event.payload.data as Record<string, unknown> | undefined)?.state ?? ''),
          );
        }
      }
    }

    await this.repo.markWebhookProcessed(event.eventId);
    return { duplicate: false };
  }

  private async markRefunded(
    payment: Payment,
    rawPayload: Record<string, unknown>,
    state: string,
  ): Promise<SettlementResult> {
    payment.status = 'refunded';
    payment.rawPayload = rawPayload;
    payment.updatedAt = new Date();
    const saved = await this.repo.savePayment(payment);
    const reservation =
      (await this.repo.updateReservationPaymentStatus(payment.reservationId, 'refunded')) ??
      (await this.repo.findPaymentByTracker(payment.tracker ?? ''))?.reservation;
    if (!reservation) throw new AppError(404, 'Reservation not found', 'RESERVATION_NOT_FOUND');
    return {
      payment: saved,
      reservation,
      requiresRefund: false,
      ...(state ? { gatewayState: state } : {}),
    } as SettlementResult;
  }

  private async initiateRefund(
    payment: Payment,
    reservation: Reservation,
  ): Promise<SettlementResult> {
    if (!payment.tracker) {
      throw new AppError(409, 'Payment has no tracker for a refund', 'NO_PAYMENT_TRACKER');
    }
    if (payment.status === 'refunded') {
      return { payment, reservation, requiresRefund: false };
    }
    const tracker = payment.tracker;
    payment.status = 'refund_pending';
    payment.updatedAt = new Date();
    payment = await this.repo.savePayment(payment);

    try {
      const refund = await this.gateway.refund({
        tracker,
        amount: payment.amount,
        currency: payment.currency,
      });
      if (refund.refunded) {
        return this.markRefunded(payment, refund.payload, refund.state);
      }
      payment.rawPayload = refund.payload;
      payment.updatedAt = new Date();
      payment = await this.repo.savePayment(payment);
      return { payment, reservation, requiresRefund: false };
    } catch (error) {
      payment.rawPayload = {
        refundError: error instanceof Error ? error.message : 'Unknown refund error',
      };
      payment.updatedAt = new Date();
      await this.repo.savePayment(payment);
      throw new AppError(502, 'Refund could not be started', 'REFUND_FAILED');
    }
  }
}
