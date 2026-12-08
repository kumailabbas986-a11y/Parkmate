import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { AppError } from '../errors.js';
import type { PublicUser, User, UserRole } from '../types.js';
import type { Repository } from '../store/types.js';

const tokenLifetime = '7d';

function publicUser(user: User): PublicUser {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    role: user.role,
    university: user.university,
    createdAt: user.createdAt,
  };
}

export class AuthService {
  constructor(
    private readonly repo: Repository,
    private readonly jwtSecret: string,
  ) {}

  async register(input: {
    name: string;
    email: string;
    password: string;
    role?: UserRole;
  }) {
    const email = input.email.trim().toLowerCase();
    const existing = await this.repo.findUserByEmail(email);
    if (existing) {
      throw new AppError(409, 'An account with this email already exists', 'EMAIL_EXISTS');
    }
    const user: User = {
      id: randomUUID(),
      name: input.name.trim(),
      email,
      passwordHash: await bcrypt.hash(input.password, 12),
      role: input.role ?? 'driver',
      university: null,
      createdAt: new Date(),
    };
    try {
      await this.repo.createUser(user);
    } catch (error) {
      if ((error as { code?: string }).code === '23505') {
        throw new AppError(409, 'An account with this email already exists', 'EMAIL_EXISTS');
      }
      throw error;
    }
    return { user: publicUser(user), token: this.signToken(user) };
  }

  async createProvider(input: {
    name: string;
    email: string;
    password: string;
    university: string;
  }) {
    const email = input.email.trim().toLowerCase();
    const existing = await this.repo.findUserByEmail(email);
    if (existing) {
      throw new AppError(409, 'An account with this email already exists', 'EMAIL_EXISTS');
    }
    const user: User = {
      id: randomUUID(),
      name: input.name.trim(),
      email,
      passwordHash: await bcrypt.hash(input.password, 12),
      role: 'provider',
      university: input.university,
      createdAt: new Date(),
    };
    try {
      await this.repo.createUser(user);
    } catch (error) {
      if ((error as { code?: string }).code === '23505') {
        throw new AppError(409, 'An account with this email already exists', 'EMAIL_EXISTS');
      }
      throw error;
    }
    return publicUser(user);
  }

  async login(email: string, password: string) {
    const user = await this.repo.findUserByEmail(email.trim().toLowerCase());
    if (!user || !(await bcrypt.compare(password, user.passwordHash))) {
      throw new AppError(401, 'Email or password is incorrect', 'INVALID_CREDENTIALS');
    }
    return { user: publicUser(user), token: this.signToken(user) };
  }

  async googleLogin(input: { email: string; name: string }) {
    const email = input.email.trim().toLowerCase();
    const existing = await this.repo.findUserByEmail(email);
    if (existing) {
      return { user: publicUser(existing), token: this.signToken(existing) };
    }
    const user: User = {
      id: randomUUID(),
      name: input.name.trim() || email.split('@')[0],
      email,
      passwordHash: await bcrypt.hash(randomUUID(), 12),
      role: 'driver',
      university: null,
      createdAt: new Date(),
    };
    try {
      await this.repo.createUser(user);
    } catch (error) {
      if ((error as { code?: string }).code === '23505') {
        const raced = await this.repo.findUserByEmail(email);
        if (raced) {
          return { user: publicUser(raced), token: this.signToken(raced) };
        }
      }
      throw error;
    }
    return { user: publicUser(user), token: this.signToken(user) };
  }

  verifyToken(token: string) {
    try {
      const payload = jwt.verify(token, this.jwtSecret, {
        issuer: 'parkmate-api',
        audience: 'parkmate-app',
      }) as jwt.JwtPayload & { sub?: string; role?: UserRole };
      if (!payload.sub) throw new Error('Token has no subject');
      return { userId: payload.sub, role: payload.role ?? 'driver' };
    } catch {
      throw new AppError(401, 'Your session has expired. Sign in again.', 'INVALID_TOKEN');
    }
  }

  async me(userId: string) {
    const user = await this.repo.findUserById(userId);
    if (!user) throw new AppError(401, 'User account not found', 'USER_NOT_FOUND');
    return publicUser(user);
  }

  private signToken(user: User) {
    return jwt.sign({ role: user.role }, this.jwtSecret, {
      subject: user.id,
      expiresIn: tokenLifetime,
      issuer: 'parkmate-api',
      audience: 'parkmate-app',
    });
  }
}
