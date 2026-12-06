import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { AppError } from '../errors.js';
import type { ParkingService } from '../services/parking.js';

export function webhookRouter(service: ParkingService) {
  const router = Router();
  const limiter = rateLimit({
    windowMs: 60 * 1000,
    limit: 300,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
  });

  router.post('/', limiter, async (req, res) => {
    if (!Buffer.isBuffer(req.body) || req.body.length === 0) {
      throw new AppError(400, 'Webhook body must be raw JSON', 'INVALID_WEBHOOK_BODY');
    }
    const rawBody = req.body.toString('utf8');
    const header = req.header('x-sfpy-signature');
    const signature = Array.isArray(header) ? header[0] : header;
    const result = await service.handleWebhook(rawBody, signature);
    res.json({ received: true, duplicate: result.duplicate });
  });

  return router;
}
