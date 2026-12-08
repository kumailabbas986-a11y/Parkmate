import { createHmac, timingSafeEqual } from 'node:crypto';
import Safepay from '@sfpy/node-core';
import { AppError, PaymentVerificationError } from '../errors.js';
import type {
  CheckoutResult,
  GatewayStatus,
  PaymentGateway,
  RefundResult,
  WebhookEvent,
} from './types.js';

type UnknownRecord = Record<string, unknown>;

function record(value: unknown): UnknownRecord {
  return value && typeof value === 'object' ? (value as UnknownRecord) : {};
}

function unwrap(value: unknown): UnknownRecord {
  const outer = record(value);
  const data = record(outer.data);
  return record(data.data ?? data);
}

function stringOrNull(value: unknown): string | null {
  return typeof value === 'string' && value.length > 0 ? value : null;
}

function numberOrNull(value: unknown): number | null {
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function amountCurrency(value: unknown) {
  const source = record(value);
  return {
    amount: numberOrNull(source.amount),
    currency: stringOrNull(source.currency),
  };
}

export class SafepayGateway implements PaymentGateway {
  readonly provider = 'safepay';
  private readonly client: Safepay;
  private readonly apiKey: string;
  private readonly webhookSecret: string;
  private readonly environment: 'sandbox' | 'production';
  private readonly redirectUrl: string;
  private readonly cancelUrl: string;

  constructor(options: {
    secretKey: string;
    apiKey: string;
    webhookSecret: string;
    environment: 'sandbox' | 'live';
    publicAppUrl: string;
  }) {
    if (!options.secretKey || !options.apiKey) {
      throw new Error('SAFEPAY_SECRET_KEY and SAFEPAY_API_KEY are required');
    }
    if (!options.webhookSecret) {
      throw new Error('SAFEPAY_WEBHOOK_SECRET is required');
    }
    this.apiKey = options.apiKey;
    this.webhookSecret = options.webhookSecret;
    this.environment = options.environment === 'live' ? 'production' : 'sandbox';
    this.client = new Safepay(options.secretKey, {
      authType: 'secret',
      host:
        options.environment === 'live'
          ? 'https://api.getsafepay.com'
          : 'https://sandbox.api.getsafepay.com',
    });
    this.redirectUrl = `${options.publicAppUrl}/api/payments/return/success`;
    this.cancelUrl = `${options.publicAppUrl}/api/payments/return/cancel`;
  }

  buildRedirectUrls() {
    return { redirectUrl: this.redirectUrl, cancelUrl: this.cancelUrl };
  }

  async createCheckout(input: Parameters<PaymentGateway['createCheckout']>[0]): Promise<CheckoutResult> {
    const sessionResponse = await this.client.payments.session.setup({
      merchant_api_key: this.apiKey,
      intent: 'CYBERSOURCE',
      mode: 'payment',
      entry_mode: 'raw',
      currency: input.payment.currency,
      amount: input.payment.amount,
      // Safepay rejects any meta key other than order_id with a 500.
      metadata: {
        order_id: input.reservation.id,
      },
      include_fees: false,
    });
    const session = unwrap(sessionResponse);
    const tracker = stringOrNull(record(session.tracker).token);
    if (!tracker) {
      throw new AppError(502, 'Safepay did not return a payment tracker', 'PAYMENT_PROVIDER_ERROR');
    }

    const passportResponse = await this.client.client.passport.create();
    const passportBody = record(passportResponse);
    const passportData = passportBody.data;
    const passport = record(passportData);
    // The passport API returns the token itself under `data`, not an object.
    const tbt =
      stringOrNull(passportData) ??
      stringOrNull(passport.token) ??
      stringOrNull(passport.tbt);
    if (!tbt) {
      throw new AppError(502, 'Safepay did not return a checkout token', 'PAYMENT_PROVIDER_ERROR');
    }

    const checkoutUrl = this.client.checkout.createCheckoutUrl({
      env: this.environment,
      tbt,
      tracker,
      source: 'mobile',
      redirect_url: this.redirectUrl,
      cancel_url: this.cancelUrl,
    });
    return {
      tracker,
      checkoutUrl,
      providerPayload: {
        session: sessionResponse as UnknownRecord,
        passport: { token: tbt },
      },
    };
  }

  async fetchStatus(tracker: string): Promise<GatewayStatus> {
    const response = await this.client.reporter.payments.fetch(tracker);
    const payload = unwrap(response);
    const state = String(payload.state ?? 'UNKNOWN');
    // The tracker does not expose top-level amount/currency: they live under
    // purchase_totals.quote_amount (and mirrors) or charge.amount.
    const top = amountCurrency(payload);
    const totals = record(payload.purchase_totals);
    const quote = amountCurrency(totals.quote_amount);
    const base = amountCurrency(totals.base_amount);
    const charge = amountCurrency(record(payload.charge).amount);
    return {
      state,
      success: state === 'TRACKER_ENDED' || state === 'TRACKER_COMPLETED',
      failed: state === 'TRACKER_FAILED' || state === 'TRACKER_VOIDED',
      amount: top.amount ?? quote.amount ?? base.amount ?? charge.amount,
      currency: top.currency ?? quote.currency ?? base.currency ?? charge.currency,
      payload: payload as UnknownRecord,
    };
  }

  async refund(input: { tracker: string; amount: number; currency: string }): Promise<RefundResult> {
    const response = await this.client.order.cancel.refund(input.tracker, {
      currency: input.currency,
      amount: input.amount,
    });
    const payload = unwrap(response);
    const state = String(payload.state ?? 'UNKNOWN');
    return {
      state,
      refunded: state === 'TRACKER_REFUNDED' || state === 'TRACKER_PARTIAL_REFUND',
      payload: payload as UnknownRecord,
    };
  }

  async verifyWebhook(rawBody: string, signature: string | undefined): Promise<WebhookEvent> {
    if (!signature) throw new PaymentVerificationError('Webhook signature is missing', 401);
    const rawValid = this.signatureMatches(rawBody, signature);
    let parsed: UnknownRecord;
    try {
      parsed = JSON.parse(rawBody) as UnknownRecord;
    } catch {
      throw new PaymentVerificationError('Webhook payload is not valid JSON', 400);
    }
    if (!rawValid && !this.signatureMatches(JSON.stringify(parsed), signature)) {
      throw new PaymentVerificationError('Webhook signature is invalid', 401);
    }
    const data = record(parsed.data);
    const eventId = stringOrNull(parsed.token);
    const type = stringOrNull(parsed.type);
    if (!eventId || !type) {
      throw new PaymentVerificationError('Webhook event is missing required fields', 400);
    }
    return {
      eventId,
      type,
      tracker: stringOrNull(data.tracker),
      amount: numberOrNull(data.amount),
      currency: stringOrNull(data.currency),
      refundAmount: numberOrNull(data.refund_amount),
      payload: parsed,
    };
  }

  private signatureMatches(data: string, signature: string) {
    const expected = createHmac('sha512', this.webhookSecret).update(data).digest('hex');
    const expectedBuffer = Buffer.from(expected, 'utf8');
    const receivedBuffer = Buffer.from(signature, 'utf8');
    return (
      expectedBuffer.length === receivedBuffer.length &&
      timingSafeEqual(expectedBuffer, receivedBuffer)
    );
  }
}
