import cors from 'cors';
import express, {
  type NextFunction,
  type Request,
  type RequestHandler,
  type Response,
} from 'express';
import helmet from 'helmet';
import { ZodError } from 'zod';
import { config } from './config.js';
import { AppError } from './errors.js';
import { createPaymentGateway } from './payments/index.js';
import type { PaymentGateway } from './payments/types.js';
import { MemoryRepository } from './store/memory.js';
import { PostgresRepository } from './store/postgres.js';
import type { Repository } from './store/types.js';
import { AuthService } from './services/auth.js';
import { ParkingService } from './services/parking.js';
import { PushService } from './services/push.js';
import { MailService } from './services/mail.js';
import { verifyGoogleIdToken } from './services/firebase.js';
import { adminRouter } from './routes/admin.js';
import { authRouter } from './routes/auth.js';
import { badgesRouter } from './routes/badges.js';
import { devicesRouter } from './routes/devices.js';
import { paymentsRouter, paymentReturnRouter } from './routes/payments.js';
import { providerRouter } from './routes/provider.js';
import { reservationsRouter } from './routes/reservations.js';
import { spotsRouter } from './routes/spots.js';
import { webhookRouter } from './routes/webhooks.js';

// Vercel type-checks functions without esModuleInterop, where helmet's
// ESM default export is typed as a namespace instead of the middleware
// factory. Casting keeps the callable type in both environments.
const helmetFactory = helmet as unknown as (
  options?: Record<string, unknown>,
) => RequestHandler;

export interface AppDependencies {
  repository?: Repository;
  gateway?: PaymentGateway;
  jwtSecret?: string;
  holdMinutes?: number;
  app?: express.Express;
}

export function createApp(dependencies: AppDependencies = {}) {
  const repository =
    dependencies.repository ??
    (config.databaseUrl
      ? new PostgresRepository(config.databaseUrl)
      : new MemoryRepository());
  const gateway = dependencies.gateway ?? createPaymentGateway();
  const mail = new MailService(
    config.gmailUser,
    config.gmailAppPassword,
    config.nodeEnv !== 'production',
  );
  const auth = new AuthService(
    repository,
    dependencies.jwtSecret ?? config.jwtSecret,
    mail,
  );
  const push = new PushService(repository, config.firebaseServiceAccount);
  const parking = new ParkingService(repository, gateway, {
    holdMinutes: dependencies.holdMinutes ?? config.holdMinutes,
    currency: config.currency,
    push,
  });

  const app = dependencies.app ?? express();
  app.set('trust proxy', 1);
  app.disable('x-powered-by');
  app.use(
    config.nodeEnv === 'production'
      ? helmetFactory()
      : helmetFactory({
          strictTransportSecurity: false,
          contentSecurityPolicy: {
            directives: { 'upgrade-insecure-requests': null },
          },
        }),
  );

  const allowedOrigins = config.frontendOrigin
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  app.use(
    cors({
      origin(origin, callback) {
        if (!origin || allowedOrigins.length === 0 || allowedOrigins.includes(origin)) {
          callback(null, true);
          return;
        }
        callback(new AppError(403, 'Origin is not allowed', 'ORIGIN_NOT_ALLOWED'));
      },
    }),
  );

  app.get('/api/health', (_req, res) => {
    res.json({
      status: 'ok',
      paymentProvider: gateway.provider,
      database: config.databaseUrl ? 'supabase-postgres' : 'in-memory',
      time: new Date().toISOString(),
    });
  });

  app.get('/', (_req, res) => {
    res.json({
      service: 'ParkMate API',
      status: 'ok',
      message: 'ParkMate backend is running. Open the mobile app to use it.',
      endpoints: {
        health: '/api/health',
        spots: '/api/spots',
        login: '/api/auth/login',
      },
    });
  });

  app.use(
    '/api/payments/webhook',
    express.raw({ type: 'application/json', limit: '250kb' }),
    webhookRouter(parking),
  );

  app.use(express.json({ limit: '100kb' }));
  app.use(express.urlencoded({ extended: false, limit: '20kb' }));

  app.use(
    '/api/auth',
    authRouter(auth, (idToken) =>
      verifyGoogleIdToken(config.firebaseServiceAccount, idToken),
    ),
  );
  app.use('/api/admin', adminRouter(repository, auth));
  app.use('/api/provider', providerRouter(repository, auth, parking));
  app.use('/api/spots', spotsRouter(repository, auth));
  app.use('/api/reservations', reservationsRouter(parking, auth));
  app.use('/api/badges', badgesRouter(repository, auth, parking));
  app.use('/api/devices', devicesRouter(repository, auth));
  app.use('/api/payments/return', paymentReturnRouter());
  app.use('/api/payments', paymentsRouter(parking, gateway, auth));

  app.use((req, _res, next) => {
    next(new AppError(404, `Route not found: ${req.method} ${req.path}`, 'ROUTE_NOT_FOUND'));
  });

  app.use((error: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (res.headersSent) return;
    if (error instanceof ZodError) {
      res.status(400).json({
        error: {
          message: 'Request validation failed',
          code: 'VALIDATION_ERROR',
          details: error.issues.map((issue) => ({
            path: issue.path.join('.'),
            message: issue.message,
          })),
        },
      });
      return;
    }
    if (error instanceof AppError) {
      res.status(error.statusCode).json({
        error: { message: error.message, code: error.code },
      });
      return;
    }
    const pgError = error as { code?: string; detail?: string };
    if (pgError.code === '23505') {
      res.status(409).json({
        error: { message: 'That record already exists', code: 'CONFLICT' },
      });
      return;
    }
    if (pgError.code === '23503') {
      res.status(409).json({
        error: { message: 'That record is still in use', code: 'RECORD_IN_USE' },
      });
      return;
    }
    console.error(error);
    res.status(500).json({
      error: { message: 'Something went wrong on the server', code: 'INTERNAL_ERROR' },
    });
  });

  return { app, repository, gateway, auth, parking };
}
