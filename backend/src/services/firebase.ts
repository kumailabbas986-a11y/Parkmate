import { cert, getApps, initializeApp, type App } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { AppError } from '../errors.js';

const APP_NAME = 'parkmate-push';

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

export async function verifyGoogleIdToken(
  credentialsJson: string,
  idToken: string,
): Promise<GoogleIdentity> {
  const app = getFirebaseApp(credentialsJson);
  if (!app) {
    throw new AppError(
      401,
      'Google sign-in is not available right now',
      'GOOGLE_UNAVAILABLE',
    );
  }
  try {
    const decoded = await getAuth(app).verifyIdToken(idToken);
    if (!decoded.email) {
      throw new Error('Token has no email');
    }
    return { email: decoded.email, name: decoded.name ?? '' };
  } catch {
    throw new AppError(
      401,
      'Google sign-in could not be verified. Try again.',
      'GOOGLE_TOKEN_INVALID',
    );
  }
}
