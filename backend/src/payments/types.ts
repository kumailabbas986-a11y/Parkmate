import type { Payment, Reservation, User } from '../types.js';

export interface CheckoutResult {
  tracker: string;
  checkoutUrl: string;
  providerPayload: Record<string, unknown>;
}

export interface GatewayStatus {
  state: string;
  success: boolean;
  failed: boolean;
  amount: number | null;
  currency: string | null;
  payload: Record<string, unknown>;
}

export interface RefundResult {
  state: string;
  refunded: boolean;
  payload: Record<string, unknown>;
}

export interface WebhookEvent {
  eventId: string;
  type: string;
  tracker: string | null;
  amount: number | null;
  currency: string | null;
  refundAmount: number | null;
  payload: Record<string, unknown>;
}

export interface PaymentGateway {
  readonly provider: string;
  createCheckout(input: {
    payment: Payment;
    reservation: Reservation;
    user: User;
  }): Promise<CheckoutResult>;
  fetchStatus(tracker: string): Promise<GatewayStatus>;
  refund(input: { tracker: string; amount: number; currency: string }): Promise<RefundResult>;
  verifyWebhook(rawBody: string, signature: string | undefined): Promise<WebhookEvent>;
  buildRedirectUrls(): { redirectUrl: string; cancelUrl: string };
}
