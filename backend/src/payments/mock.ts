import { createHmac, timingSafeEqual } from 'node:crypto';
import { PaymentVerificationError } from '../errors.js';
import type {
  CheckoutResult,
  GatewayStatus,
  PaymentGateway,
  RefundResult,
  WebhookEvent,
} from './types.js';

interface MockState {
  state: string;
  amount: number;
  currency: string;
}

export class MockPaymentGateway implements PaymentGateway {
  readonly provider = 'mock';
  private readonly states = new Map<string, MockState>();
  private readonly webhookSecret: string;
  private readonly publicAppUrl: string;

  constructor(options: { webhookSecret?: string; publicAppUrl: string }) {
    this.webhookSecret = options.webhookSecret ?? 'mock-webhook-secret';
    this.publicAppUrl = options.publicAppUrl;
  }

  buildRedirectUrls() {
    return {
      redirectUrl: `${this.publicAppUrl}/api/payments/return/success`,
      cancelUrl: `${this.publicAppUrl}/api/payments/return/cancel`,
    };
  }

  async createCheckout(input: Parameters<PaymentGateway['createCheckout']>[0]): Promise<CheckoutResult> {
    const tracker = `track_mock_${input.payment.id}`;
    this.states.set(tracker, {
      state: 'TRACKER_STARTED',
      amount: input.payment.amount,
      currency: input.payment.currency,
    });
    return {
      tracker,
      checkoutUrl: `${this.publicAppUrl}/api/payments/mock/checkout?tracker=${encodeURIComponent(tracker)}`,
      providerPayload: { mock: true },
    };
  }

  async fetchStatus(tracker: string): Promise<GatewayStatus> {
    const state = this.states.get(tracker);
    if (!state) {
      return {
        state: 'TRACKER_NOT_FOUND',
        success: false,
        failed: true,
        amount: null,
        currency: null,
        payload: {},
      };
    }
    return {
      state: state.state,
      success: state.state === 'TRACKER_ENDED',
      failed: state.state === 'TRACKER_FAILED',
      amount: state.amount,
      currency: state.currency,
      payload: { ...state, tracker },
    };
  }

  async refund(input: { tracker: string; amount: number; currency: string }): Promise<RefundResult> {
    const state = this.states.get(input.tracker);
    if (state) state.state = 'TRACKER_REFUNDED';
    return {
      state: 'TRACKER_REFUNDED',
      refunded: true,
      payload: { tracker: input.tracker, amount: input.amount, currency: input.currency },
    };
  }

  completeMockPayment(tracker: string) {
    const state = this.states.get(tracker);
    if (state) state.state = 'TRACKER_ENDED';
  }

  failMockPayment(tracker: string) {
    const state = this.states.get(tracker);
    if (state) state.state = 'TRACKER_FAILED';
  }

  getMockState(tracker: string) {
    return this.states.get(tracker) ?? null;
  }

  async verifyWebhook(rawBody: string, signature: string | undefined): Promise<WebhookEvent> {
    if (!signature) throw new PaymentVerificationError('Webhook signature is missing', 401);
    const expected = createHmac('sha512', this.webhookSecret).update(rawBody).digest('hex');
    const expectedBuffer = Buffer.from(expected, 'utf8');
    const receivedBuffer = Buffer.from(signature, 'utf8');
    if (
      expectedBuffer.length !== receivedBuffer.length ||
      !timingSafeEqual(expectedBuffer, receivedBuffer)
    ) {
      throw new PaymentVerificationError('Webhook signature is invalid', 401);
    }
    const event = JSON.parse(rawBody) as Record<string, unknown>;
    const data = (event.data ?? {}) as Record<string, unknown>;
    if (typeof event.token !== 'string' || typeof event.type !== 'string') {
      throw new PaymentVerificationError('Webhook event is missing required fields', 400);
    }
    return {
      eventId: event.token,
      type: event.type,
      tracker: typeof data.tracker === 'string' ? data.tracker : null,
      amount: Number.isFinite(Number(data.amount)) ? Number(data.amount) : null,
      currency: typeof data.currency === 'string' ? data.currency : null,
      refundAmount: Number.isFinite(Number(data.refund_amount)) ? Number(data.refund_amount) : null,
      payload: event,
    };
  }
}
