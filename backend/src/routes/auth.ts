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

const forgotPasswordSchema = z.object({
  email: z.string().trim().email().max(254),
});

const otpSchema = z.object({
  email: z.string().trim().email().max(254),
  otp: z.string().trim().regex(/^\d{6}$/, 'Enter the 6-digit code'),
});

const changePasswordSchema = z.object({
  newPassword: z.string().min(8).max(72),
});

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

  router.post('/forgot-password', limiter, async (req, res) => {
    const input = forgotPasswordSchema.parse(req.body);
    await auth.requestPasswordReset(input.email);
    res.json({ ok: true });
  });

  router.post('/verify-reset-otp', limiter, async (req, res) => {
    const input = otpSchema.parse(req.body);
    res.json(await auth.verifyPasswordResetOtp(input.email, input.otp));
  });

  router.post('/password', requireAuth(auth), async (req, res) => {
    const input = changePasswordSchema.parse(req.body);
    res.json({ user: await auth.changePassword(req.user!.userId, input.newPassword) });
  });

  router.get('/me', requireAuth(auth), async (req, res) => {
    res.json({ user: await auth.me(req.user!.userId) });
  });

  return router;
}
