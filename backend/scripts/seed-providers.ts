import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import 'dotenv/config';
import { PostgresRepository } from '../src/store/postgres.js';
import { UNIVERSITIES } from '../src/universities.js';

const connectionString = process.env.DATABASE_URL;
const password = process.env.PROVIDER_PASSWORD ?? 'Provider@12345';

if (!connectionString) {
  console.error('DATABASE_URL is required.');
  process.exit(1);
}
if (password.length < 8) {
  console.error('PROVIDER_PASSWORD must be at least 8 characters.');
  process.exit(1);
}

const slugByUniversity: Record<(typeof UNIVERSITIES)[number], string> = {
  'Riphah International University': 'ProviderRIU',
  'Allama Iqbal University': 'ProviderAIOU',
  NUST: 'ProviderNUST',
  CUST: 'ProviderCUST',
  NUTECH: 'ProviderNUTECH',
};

const repo = new PostgresRepository(connectionString);
try {
  const passwordHash = await bcrypt.hash(password, 12);
  for (const university of UNIVERSITIES) {
    const email = `${slugByUniversity[university]}@parkmate.pk`;
    const existing = await repo.findUserByEmail(email);
    if (existing) {
      console.log(`Provider already exists: ${email}`);
      continue;
    }
    await repo.createUser({
      id: randomUUID(),
      name: `${university} Provider`,
      email,
      passwordHash,
      role: 'provider',
      university,
      createdAt: new Date(),
    });
    console.log(`Provider created: ${email} (${university})`);
  }
} finally {
  await repo.close();
}
