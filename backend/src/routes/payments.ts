import { Router } from 'express';
import { z } from 'zod';
import { AppError } from '../errors.js';
import { MockPaymentGateway } from '../payments/mock.js';
import type { PaymentGateway } from '../payments/types.js';
import type { AuthService } from '../services/auth.js';
import type { ParkingService } from '../services/parking.js';
import { publicPayment } from '../serializers.js';
import { requireAuth } from './auth-middleware.js';

const checkoutSchema = z.object({ reservationId: z.string().uuid() });
const idSchema = z.string().uuid();

function page(title: string, body: string) {
  return `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title><style>body{font-family:system-ui,sans-serif;background:#f5f8f7;color:#172b2a;margin:0;padding:32px}.card{max-width:420px;margin:8vh auto;background:#fff;border:1px solid #e4ece9;border-radius:18px;padding:28px}a,button{display:block;width:100%;box-sizing:border-box;border:0;border-radius:12px;padding:14px;background:#16877b;color:#fff;text-align:center;text-decoration:none;font-weight:700;font-size:15px;margin-top:12px;cursor:pointer}.cancel{background:#e8f5f1;color:#116a61}</style></head><body><main class="card"><h1>${title}</h1>${body}</main></body></html>`;
}

export function paymentsRouter(
  service: ParkingService,
  gateway: PaymentGateway,
  auth: AuthService,
) {
  const router = Router();

  router.post('/checkout', requireAuth(auth), async (req, res) => {
    const input = checkoutSchema.parse(req.body);
    const result = await service.createCheckout(req.user!.userId, input.reservationId);
    res.status(201).json({ ...result, payment: publicPayment(result.payment) });
  });

  router.get('/:id/status', requireAuth(auth), async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const result = await service.refreshPaymentStatus(req.user!.userId, id);
    res.json({ ...result, payment: publicPayment(result.payment) });
  });

  if (gateway instanceof MockPaymentGateway) {
    router.get('/mock/checkout', (req, res) => {
      const tracker = String(req.query.tracker ?? '');
      const state = gateway.getMockState(tracker);
      if (!state) throw new AppError(404, 'Mock checkout not found', 'MOCK_CHECKOUT_NOT_FOUND');
      res.type('html').send(
        page(
          'ParkMate test checkout',
          `<p>Amount: <strong>${(state.amount / 100).toFixed(2)} ${state.currency}</strong></p>
           <p>This is a development-only checkout. No real money is charged.</p>
           <form method="post" action="/api/payments/mock/complete">
             <input type="hidden" name="tracker" value="${tracker}">
             <button type="submit">Complete test payment</button>
           </form>
           <a class="cancel" href="/api/payments/mock/cancel?tracker=${encodeURIComponent(tracker)}">Cancel</a>`,
        ),
      );
    });

    router.post('/mock/complete', (req, res) => {
      const tracker = String(req.body.tracker ?? '');
      if (!gateway.getMockState(tracker)) {
        throw new AppError(404, 'Mock checkout not found', 'MOCK_CHECKOUT_NOT_FOUND');
      }
      gateway.completeMockPayment(tracker);
      res.redirect('/api/payments/return/success');
    });

    router.get('/mock/cancel', (req, res) => {
      const tracker = String(req.query.tracker ?? '');
      gateway.failMockPayment(tracker);
      res.redirect('/api/payments/return/cancel');
    });
  }

  return router;
}

export function paymentReturnRouter() {
  const router = Router();
  router.get('/success', (_req, res) => {
    res
      .type('html')
      .send(
        page(
          'Payment complete',
          '<p>Your payment was submitted. Return to the ParkMate app; it will verify the payment with the server.</p>',
        ),
      );
  });
  router.get('/cancel', (_req, res) => {
    res
      .type('html')
      .send(page('Payment cancelled', '<p>Return to the ParkMate app to try again.</p>'));
  });
  return router;
}
