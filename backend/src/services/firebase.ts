import { cert, getApps, initializeApp, type App } from 'firebase-admin/app';
import jwt from 'jsonwebtoken';
import { AppError } from '../errors.js';

const APP_NAME = 'parkmate-push';
const SECURE_TOKEN_CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';

// firebase-admin/auth is unusable on Vercel: it pulls jwks-rsa, which
// require()s the ESM-only jose package and kills the function at load.
let cachedProjectId: string | undefined;
let certCache: { certs: Record<string, string>; expiresAt: number } | null = null;

export function getFirebaseApp(credentialsJson: string): App | null {
  if (credentialsJson.trim() === '') return null;
  const existing = getApps().find((candidate) => candidate.name === APP_NAME);
  if (existing) return existing;
  try {
    return initializeApp(
      { credential: cert(JSON.parse(credentialsJson)) },
      APP_NAME,
    );
  } catch {
    console.error(
      'Firebase credentials are unusable: FIREBASE_SERVICE_ACCOUNT_JSON is not valid JSON',
    );
    return null;
  }
}

export interface GoogleIdentity {
  email: string;
  name: string;
}

function readProjectId(credentialsJson: string): string | null {
  if (credentialsJson.trim() === '') return null;
  if (cachedProjectId !== undefined) return cachedProjectId || null;
  try {
    const parsed = JSON.parse(credentialsJson) as { project_id?: unknown };
    cachedProjectId = typeof parsed.project_id === 'string' ? parsed.project_id : '';
  } catch {
    cachedProjectId = '';
  }
  return cachedProjectId || null;
}

async function getSecureTokenCerts(): Promise<Record<string, string>> {
  if (certCache && certCache.expiresAt > Date.now()) return certCache.certs;
  const response = await fetch(SECURE_TOKEN_CERTS_URL);
  if (!response.ok) {
    throw new Error(`Secure token certificate fetch failed with ${response.status}`);
  }
  const certs = (await response.json()) as Record<string, string>;
  const maxAge = Number(
    /max-age=(\d+)/.exec(response.headers.get('cache-control') ?? '')?.[1] ?? 3600,
  );
  certCache = { certs, expiresAt: Date.now() + maxAge * 1000 };
  return certs;
}

export async function verifyGoogleIdToken(
  credentialsJson: string,
  idToken: string,
): Promise<GoogleIdentity> {
  const projectId = readProjectId(credentialsJson);
  if (!projectId) {
    throw new AppError(
      401,
      'Google sign-in is not available right now',
      'GOOGLE_UNAVAILABLE',
    );
  }
  try {
    const envelope = jwt.decode(idToken, { complete: true });
    const kid = (envelope?.header as { kid?: string } | undefined)?.kid;
    if (!kid) throw new Error('Token has no key id');
    const certificate = (await getSecureTokenCerts())[kid];
    if (!certificate) throw new Error('Token was signed with an unknown key');
    const payload = jwt.verify(idToken, certificate, {
      algorithms: ['RS256'],
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
    }) as jwt.JwtPayload;
    if (!payload.sub) throw new Error('Token has no subject');
    const email = typeof payload.email === 'string' ? payload.email : '';
    if (!email) throw new Error('Token has no email');
    return { email, name: typeof payload.name === 'string' ? payload.name : '' };
  } catch {
    throw new AppError(
      401,
      'Google sign-in could not be verified. Try again.',
      'GOOGLE_TOKEN_INVALID',
    );
  }
}
