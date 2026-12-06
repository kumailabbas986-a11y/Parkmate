import { Router } from 'express';
import { z } from 'zod';
import { AppError } from '../errors.js';
import type { AuthService } from '../services/auth.js';
import type { ParkingService } from '../services/parking.js';
import type { Repository } from '../store/types.js';
import type { NewParkingSpot } from '../types.js';
import { adminPayment } from '../serializers.js';
import { requireAuth, requireProvider } from './auth-middleware.js';
import { spotSchema } from './spots.js';

const providerSpotSchema = spotSchema.omit({ university: true });
const updateSpotSchema = providerSpotSchema
  .partial()
  .refine((value) => Object.keys(value).length > 0, 'At least one field is required');

const idSchema = z.string().uuid();

const rejectSchema = z.object({
  reason: z.string().trim().min(3).max(500),
});

export function providerRouter(
  repo: Repository,
  auth: AuthService,
  parking: ParkingService,
) {
  const router = Router();
  router.use(requireAuth(auth), requireProvider(auth, repo));
  router.use(async (_req, _res, next) => {
    try {
      await repo.expirePendingReservations(new Date());
      next();
    } catch (error) {
      next(error);
    }
  });

  const universityOf = (user: { university?: string | null } | undefined) => {
    const university = user?.university;
    if (!university) {
      throw new AppError(403, 'A university provider account is required', 'PROVIDER_REQUIRED');
    }
    return university;
  };

  router.get('/summary', async (req, res) => {
    const university = universityOf(req.user);
    const [spots, reservations, payments] = await Promise.all([
      repo.listSpotsByUniversity(university),
      repo.listReservationsByUniversity(university),
      repo.listPaymentsByUniversity(university),
    ]);
    const succeeded = payments.filter((payment) => payment.status === 'succeeded');
    res.json({
      summary: {
        university,
        totalSpots: spots.length,
        totalReservations: reservations.length,
        pendingApprovals: reservations.filter(
          (reservation) => reservation.status === 'pending_approval',
        ).length,
        activeReservations: reservations.filter(
          (reservation) =>
            reservation.status === 'pending_approval' ||
            reservation.status === 'pending_payment' ||
            reservation.status === 'confirmed',
        ).length,
        paidReservations: reservations.filter(
          (reservation) => reservation.paymentStatus === 'paid',
        ).length,
        totalPayments: payments.length,
        succeededPayments: succeeded.length,
        revenueMinor: succeeded.reduce((sum, payment) => sum + payment.amount, 0),
        currency: payments[0]?.currency ?? 'PKR',
      },
    });
  });

  router.get('/spots', async (req, res) => {
    res.json({ spots: await repo.listSpotsByUniversity(universityOf(req.user)) });
  });

  router.post('/spots', async (req, res) => {
    const input = providerSpotSchema.parse(req.body);
    const spot = await repo.createSpot({
      ...input,
      ownerId: req.user!.userId,
      university: universityOf(req.user),
    } satisfies NewParkingSpot);
    res.status(201).json({ spot });
  });

  router.patch('/spots/:id', async (req, res) => {
    const university = universityOf(req.user);
    const id = idSchema.parse(req.params.id);
    const existing = await repo.getSpot(id);
    if (!existing || existing.university !== university) {
      throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    }
    const update = updateSpotSchema.parse(req.body);
    const spot = await repo.updateSpot(id, update);
    if (!spot) {
      const refreshed = await repo.getSpot(id);
      if (refreshed) {
        throw new AppError(
          409,
          `Total spaces cannot be lower than the ${refreshed.availableSpaces} spaces currently held`,
          'SPOT_CAPACITY_CONFLICT',
        );
      }
      throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    }
    res.json({ spot });
  });

  router.delete('/spots/:id', async (req, res) => {
    const university = universityOf(req.user);
    const id = idSchema.parse(req.params.id);
    const existing = await repo.getSpot(id);
    if (!existing || existing.university !== university) {
      throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    }
    try {
      await repo.deleteSpot(id);
      res.status(204).end();
    } catch (error) {
      if ((error as { code?: string }).code === '23503') {
        throw new AppError(
          409,
          'This parking spot has reservations and cannot be deleted',
          'SPOT_IN_USE',
        );
      }
      throw error;
    }
  });

  router.get('/reservations', async (req, res) => {
    res.json({
      reservations: await repo.listReservationsByUniversity(universityOf(req.user)),
    });
  });

  router.get('/payments', async (req, res) => {
    const payments = await repo.listPaymentsByUniversity(universityOf(req.user));
    res.json({ payments: payments.map(adminPayment) });
  });

  router.post('/reservations/:id/approve', async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const reservation = await parking.approveReservation(universityOf(req.user), id);
    res.json({ reservation });
  });

  router.post('/reservations/:id/reject', async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const input = rejectSchema.parse(req.body);
    const reservation = await parking.rejectReservation(
      universityOf(req.user),
      id,
      input.reason,
    );
    res.json({ reservation });
  });

  return router;
}
