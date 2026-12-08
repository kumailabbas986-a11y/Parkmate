import { Router } from 'express';
import { z } from 'zod';
import { AppError } from '../errors.js';
import type { AuthService } from '../services/auth.js';
import type { ParkingService } from '../services/parking.js';
import type { Repository } from '../store/types.js';
import { requireAuth } from './auth-middleware.js';

const seenSchema = z.object({
  section: z.enum(['reservations', 'requests', 'users']),
});

export function badgesRouter(
  repo: Repository,
  auth: AuthService,
  parking?: ParkingService,
) {
  const router = Router();
  router.use(requireAuth(auth));

  router.get('/', async (req, res) => {
    void parking?.sendExpiryRemindersThrottled();
    const user = req.user!;
    const seen = await repo.getSeenTimestamps(user.userId);
    if (user.role === 'provider') {
      const account = await repo.findUserById(user.userId);
      const requests = account?.university
        ? await repo.countPendingApprovalsSince(account.university, seen.requests)
        : 0;
      res.json({ badges: { requests } });
      return;
    }
    if (user.role === 'admin') {
      res.json({ badges: { users: await repo.countNewUsersSince(seen.users) } });
      return;
    }
    res.json({
      badges: {
        reservations: await repo.countReviewedReservationsSince(
          user.userId,
          seen.reservations,
        ),
      },
    });
  });

  router.post('/seen', async (req, res) => {
    const { section } = seenSchema.parse(req.body);
    const user = req.user!;
    const sectionRole =
      section === 'reservations'
        ? 'driver'
        : section === 'requests'
        ? 'provider'
        : 'admin';
    if (user.role !== sectionRole) {
      throw new AppError(
        403,
        'This section does not belong to your account',
        'SECTION_NOT_ALLOWED',
      );
    }
    await repo.markSectionSeen(user.userId, section);
    res.json({ ok: true });
  });

  return router;
}
