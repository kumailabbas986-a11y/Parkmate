import 'dotenv/config';

function requiredInProduction(name: string, value: string | undefined) {
  if (process.env.NODE_ENV === 'production' && !value) {
    throw new Error(`${name} is required in production`);
  }
  return value ?? '';
}

export const config = {
  port: Number(process.env.PORT ?? 4000),
  nodeEnv: process.env.NODE_ENV ?? 'development',
  databaseUrl: process.env.DATABASE_URL ?? '',
  jwtSecret: requiredInProduction(
    'JWT_SECRET',
    process.env.JWT_SECRET ?? 'parkmate-local-development-secret-change-me',
  ),
  frontendOrigin: process.env.FRONTEND_ORIGIN ?? '',
  publicAppUrl: process.env.PUBLIC_APP_URL ?? 'http://localhost:4000',
  holdMinutes: Number(process.env.HOLD_MINUTES ?? 15),
  currency: process.env.CURRENCY ?? 'PKR',
  paymentProvider: process.env.PAYMENT_PROVIDER ?? 'mock',
  firebaseServiceAccount: process.env.FIREBASE_SERVICE_ACCOUNT_JSON ?? '',
  gmailUser: process.env.GMAIL_USER ?? '',
  gmailAppPassword: process.env.GMAIL_APP_PASSWORD ?? '',
  safepay: {
    secretKey: process.env.SAFEPAY_SECRET_KEY ?? '',
    apiKey: process.env.SAFEPAY_API_KEY ?? '',
    webhookSecret: process.env.SAFEPAY_WEBHOOK_SECRET ?? '',
    environment: (process.env.SAFEPAY_ENVIRONMENT === 'live'
      ? 'live'
      : 'sandbox') as 'live' | 'sandbox',
  },
};

export function toPublicUser<T extends { passwordHash: string }>(user: T) {
  const { passwordHash: _passwordHash, ...publicUser } = user;
  return publicUser;
}
