import { cert, getApps, initializeApp, type App } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import type { Repository } from '../store/types.js';

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
}

const APP_NAME = 'parkmate-push';
const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-argument',
  'messaging/invalid-registration-token',
]);

export class PushService {
  private app: App | null = null;
  private disabled: boolean;

  constructor(
    private readonly repo: Repository,
    private readonly credentialsJson: string,
  ) {
    this.disabled = credentialsJson.trim() === '';
  }

  get enabled() {
    return !this.disabled;
  }

  private getApp(): App | null {
    if (this.disabled) return null;
    if (this.app) return this.app;
    try {
      const credential = cert(JSON.parse(this.credentialsJson));
      const existing = getApps().find((candidate) => candidate.name === APP_NAME);
      this.app = existing ?? initializeApp({ credential }, APP_NAME);
      return this.app;
    } catch {
      this.disabled = true;
      console.error('Push notifications disabled: FIREBASE_SERVICE_ACCOUNT_JSON is not valid JSON');
      return null;
    }
  }

  async toUser(userId: string, payload: PushPayload) {
    await this.toUsers([userId], payload);
  }

  async toUsers(userIds: string[], payload: PushPayload) {
    const app = this.getApp();
    if (!app || userIds.length === 0) return;
    try {
      const tokens = await this.repo.listDeviceTokens(userIds);
      if (tokens.length === 0) return;
      const response = await getMessaging(app).sendEachForMulticast({
        tokens,
        notification: { title: payload.title, body: payload.body },
        data: payload.data,
        android: { priority: 'high' },
      });
      const invalid: string[] = [];
      response.responses.forEach((result, index) => {
        if (result.success) return;
        if (INVALID_TOKEN_CODES.has(result.error?.code ?? '')) {
          invalid.push(tokens[index]);
        }
      });
      if (invalid.length > 0) await this.repo.removeDeviceTokens(invalid);
    } catch (error) {
      console.error(
        'Push send failed:',
        error instanceof Error ? error.message : String(error),
      );
    }
  }
}
