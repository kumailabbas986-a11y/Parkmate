import { config } from '../config.js';
import { MockPaymentGateway } from './mock.js';
import { SafepayGateway } from './safepay.js';
import type { PaymentGateway } from './types.js';

export function createPaymentGateway(): PaymentGateway {
  if (config.paymentProvider === 'safepay') {
    return new SafepayGateway({
      secretKey: config.safepay.secretKey,
      apiKey: config.safepay.apiKey,
      webhookSecret: config.safepay.webhookSecret,
      environment: config.safepay.environment,
      publicAppUrl: config.publicAppUrl,
    });
  }
  if (config.paymentProvider !== 'mock') {
    throw new Error(`Unsupported PAYMENT_PROVIDER: ${config.paymentProvider}`);
  }
  return new MockPaymentGateway({
    publicAppUrl: config.publicAppUrl,
    webhookSecret: process.env.MOCK_WEBHOOK_SECRET ?? 'mock-webhook-secret',
  });
}

export type { PaymentGateway } from './types.js';
