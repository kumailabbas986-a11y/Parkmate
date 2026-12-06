import { Router } from 'express';
import type { AuthService } from '../services/auth.js';
import type { Repository } from '../store/types.js';
import { adminPayment, publicUser } from '../serializers.js';
import { requireAdmin, requireAuth } from './auth-middleware.js';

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
            reservation.status === 'pending_payment' || reservation.status === 'confirmed',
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
