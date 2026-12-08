import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import { z } from 'zod';
import type { AuthService } from '../services/auth.js';
import { requireAuth } from './auth-middleware.js';

const registerSchema = z.object({
  name: z.string().trim().min(2).max(120),
  email: z.string().trim().email().max(254),
  password: z.string().min(8).max(72),
});

const loginSchema = z.object({
  email: z.string().trim().email().max(254),
  password: z.string().min(1).max(72),
});

const googleSchema = z.object({ idToken: z.string().min(20).max(8192) });

export function authRouter(
  auth: AuthService,
  verifyGoogleToken: (idToken: string) => Promise<{ email: string; name: string }>,
) {
  const router = Router();
  const limiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: 20,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    message: { error: { message: 'Too many attempts. Try again later.', code: 'RATE_LIMITED' } },
  });

  router.post('/register', limiter, async (req, res) => {
    const input = registerSchema.parse(req.body);
    res.status(201).json(await auth.register(input));
  });

  router.post('/login', limiter, async (req, res) => {
    const input = loginSchema.parse(req.body);
    res.json(await auth.login(input.email, input.password));
  });

  router.post('/google', limiter, async (req, res) => {
    const input = googleSchema.parse(req.body);
    const identity = await verifyGoogleToken(input.idToken);
    res.json(await auth.googleLogin(identity));
  });

  router.get('/me', requireAuth(auth), async (req, res) => {
    res.json({ user: await auth.me(req.user!.userId) });
  });

  return router;
}
