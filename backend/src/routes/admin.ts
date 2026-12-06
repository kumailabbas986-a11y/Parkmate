import { Router } from 'express';
import { z } from 'zod';
import type { AuthService } from '../services/auth.js';
import type { Repository } from '../store/types.js';
import { adminPayment, publicUser } from '../serializers.js';
import { requireAdmin, requireAuth } from './auth-middleware.js';
import { universitySchema } from './spots.js';

const providerSchema = z.object({
  name: z.string().trim().min(2).max(120),
  email: z.string().trim().email().max(254),
  password: z.string().min(8).max(72),
  university: universitySchema,
});

export function adminRouter(repo: Repository, auth: AuthService) {
  const router = Router();
  router.use(requireAuth(auth), requireAdmin);
  router.use(async (_req, _res, next) => {
    try {
      await repo.expirePendingReservations(new Date());
      next();
    } catch (error) {
      next(error);
    }
  });

  router.get('/users', async (_req, res) => {
    const users = await repo.listUsers();
    res.json({ users: users.map(publicUser) });
  });

  router.get('/providers', async (_req, res) => {
    const users = await repo.listUsers();
    res.json({
      providers: users.filter((user) => user.role === 'provider').map(publicUser),
    });
  });

  router.post('/providers', async (req, res) => {
    const input = providerSchema.parse(req.body);
    const provider = await auth.createProvider(input);
    res.status(201).json({ provider });
  });

  router.get('/reservations', async (_req, res) => {
    res.json({ reservations: await repo.listAllReservations() });
  });

  router.get('/payments', async (_req, res) => {
    const payments = await repo.listAllPayments();
    res.json({ payments: payments.map(adminPayment) });
  });

  router.get('/overview', async (_req, res) => {
    const [users, spots, reservations, payments] = await Promise.all([
      repo.listUsers(),
      repo.listSpots(),
      repo.listAllReservations(),
      repo.listAllPayments(),
    ]);
    const succeeded = payments.filter((payment) => payment.status === 'succeeded');
    res.json({
      overview: {
        totalUsers: users.length,
        totalSpots: spots.length,
        totalReservations: reservations.length,
        activeReservations: reservations.filter(
          (reservation) =>
            reservation.status === 'pending_approval' ||
            reservation.status === 'pending_payment' ||
            reservation.status === 'confirmed',
        ).length,
        pendingApprovals: reservations.filter(
          (reservation) => reservation.status === 'pending_approval',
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

  return router;
}
