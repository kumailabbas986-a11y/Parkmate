import type { NextFunction, Request, Response } from 'express';
import { AppError } from '../errors.js';
import type { AuthService } from '../services/auth.js';

export function requireAuth(auth: AuthService) {
  return (req: Request, _res: Response, next: NextFunction) => {
    const header = req.header('authorization') ?? '';
    const [scheme, token] = header.split(' ');
    if (scheme !== 'Bearer' || !token) {
      next(new AppError(401, 'Sign in to continue', 'AUTH_REQUIRED'));
      return;
    }
    try {
      req.user = auth.verifyToken(token);
      next();
    } catch (error) {
      next(error);
    }
  };
}

export function requireAdmin(req: Request, _res: Response, next: NextFunction) {
  if (req.user?.role !== 'admin') {
    next(new AppError(403, 'Administrator access is required', 'ADMIN_REQUIRED'));
    return;
  }
  next();
}
