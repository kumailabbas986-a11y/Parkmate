import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import 'dotenv/config';
import { PostgresRepository } from '../src/store/postgres.js';

const connectionString = process.env.DATABASE_URL;
const email = process.env.ADMIN_EMAIL?.trim().toLowerCase();
const password = process.env.ADMIN_PASSWORD;
const name = process.env.ADMIN_NAME?.trim() || 'ParkMate Admin';

if (!connectionString || !email || !password) {
  console.error('DATABASE_URL, ADMIN_EMAIL and ADMIN_PASSWORD are required.');
  process.exit(1);
}
if (password.length < 8) {
  console.error('ADMIN_PASSWORD must be at least 8 characters.');
  process.exit(1);
}

const repo = new PostgresRepository(connectionString);
try {
  const existing = await repo.findUserByEmail(email);
  if (existing) {
    console.log(`Admin account already exists: ${email}`);
  } else {
    await repo.createUser({
      id: randomUUID(),
      name,
      email,
      passwordHash: await bcrypt.hash(password, 12),
      role: 'admin',
      university: null,
      createdAt: new Date(),
    });
    console.log(`Admin account created: ${email}`);
  }
} finally {
  await repo.close();
}
