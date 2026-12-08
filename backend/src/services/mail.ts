import nodemailer, { type Transporter } from 'nodemailer';
import { AppError } from '../errors.js';

export class MailService {
  private readonly transporter: Transporter | null;

  constructor(
    private readonly senderAddress: string,
    appPassword: string,
    private readonly allowConsoleFallback: boolean,
  ) {
    this.transporter =
      senderAddress && appPassword
        ? nodemailer.createTransport({
            host: 'smtp.gmail.com',
            port: 465,
            secure: true,
            auth: { user: senderAddress, pass: appPassword },
          })
        : null;
  }

  async sendPasswordResetCode(to: string, name: string, code: string) {
    if (!this.transporter) {
      if (this.allowConsoleFallback) {
        console.log(`[mail:dev] password reset code for ${to}: ${code}`);
        return;
      }
      throw new AppError(
        503,
        'Email sending is not configured. Contact support.',
        'EMAIL_UNAVAILABLE',
      );
    }
    const greeting = name.trim() ? `Hi ${name.trim()},` : 'Hi,';
    try {
      await this.transporter.sendMail({
        from: `ParkMate <${this.senderAddress}>`,
        to,
        subject: 'Your ParkMate password reset code',
        text: [
          greeting,
          '',
          `Your ParkMate password reset code is ${code}.`,
          'It expires in 10 minutes and can be used once.',
          '',
          'If you did not ask to reset your password, you can ignore this email.',
        ].join('\n'),
        html: `
          <div style="font-family:Segoe UI,Arial,sans-serif;color:#0F2E2A;line-height:1.6">
            <p>${greeting}</p>
            <p>Your ParkMate password reset code is:</p>
            <p style="font-size:30px;font-weight:700;letter-spacing:6px;margin:12px 0">${code}</p>
            <p>It expires in 10 minutes and can be used once.</p>
            <p style="color:#5B6B68">If you did not ask to reset your password, you can ignore this email.</p>
          </div>
        `,
      });
    } catch (error) {
      console.error('Password reset email failed to send:', error);
      throw new AppError(
        502,
        'We could not send the email. Please try again.',
        'EMAIL_SEND_FAILED',
      );
    }
  }
}
