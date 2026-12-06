import type { UserRole } from './types.js';

declare global {
  namespace Express {
    interface Request {
      user?: {
        userId: string;
        role: UserRole;
        university?: string | null;
      };
    }
  }
}

export {};
