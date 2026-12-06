export class AppError extends Error {
  constructor(
    public readonly statusCode: number,
    message: string,
    public readonly code = 'REQUEST_ERROR',
  ) {
    super(message);
    this.name = 'AppError';
  }
}

export class PaymentVerificationError extends AppError {
  constructor(message = 'Payment details could not be verified', statusCode = 502) {
    super(statusCode, message, 'PAYMENT_VERIFICATION_FAILED');
    this.name = 'PaymentVerificationError';
  }
}
