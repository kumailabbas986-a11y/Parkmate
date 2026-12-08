import { Router } from 'express';
import { z } from 'zod';
import type { AuthService } from '../services/auth.js';
import type { Repository } from '../store/types.js';
import { requireAuth } from './auth-middleware.js';

const tokenSchema = z.string().trim().min(10).max(4096);

const registerSchema = z.object({
  token: tokenSchema,
  platform: z.enum(['android', 'ios', 'web']).default('android'),
});

const unregisterSchema = z.object({ token: tokenSchema });

export function devicesRouter(repo: Repository, auth: AuthService) {
  const router = Router();
  router.use(requireAuth(auth));

  router.post('/', async (req, res) => {
    const input = registerSchema.parse(req.body);
    await repo.addDeviceToken(req.user!.userId, input.token, input.platform);
    res.status(201).json({ ok: true });
  });

  router.post('/unregister', async (req, res) => {
    const input = unregisterSchema.parse(req.body);
    await repo.removeDeviceToken(req.user!.userId, input.token);
    res.json({ ok: true });
  });

  return router;
}
