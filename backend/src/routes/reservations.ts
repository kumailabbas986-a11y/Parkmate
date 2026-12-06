import { Router } from 'express';
import { z } from 'zod';
import type { AuthService } from '../services/auth.js';
import type { ParkingService } from '../services/parking.js';
import { publicPayment } from '../serializers.js';
import { requireAuth } from './auth-middleware.js';

const createReservationSchema = z.object({
  spotId: z.string().uuid(),
  startsAt: z.string().datetime({ offset: true }),
  hours: z.number().int().min(1).max(24),
});

const idSchema = z.string().uuid();

export function reservationsRouter(service: ParkingService, auth: AuthService) {
  const router = Router();
  router.use(requireAuth(auth));

  router.post('/', async (req, res) => {
    const input = createReservationSchema.parse(req.body);
    const reservation = await service.createReservation(req.user!.userId, {
      spotId: input.spotId,
      startsAt: new Date(input.startsAt),
      hours: input.hours,
    });
    res.status(201).json({ reservation });
  });

  router.get('/me', async (req, res) => {
    res.json({ reservations: await service.listReservations(req.user!.userId) });
  });

  router.get('/:id', async (req, res) => {
    const id = idSchema.parse(req.params.id);
    res.json({ reservation: await service.getReservation(req.user!.userId, id) });
  });

  router.delete('/:id', async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const result = await service.cancelReservation(req.user!.userId, id);
    res.json({
      ...result,
      ...(result.payment ? { payment: publicPayment(result.payment) } : {}),
    });
  });

  return router;
}
