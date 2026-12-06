import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import 'dotenv/config';
import { pgPoolConfig } from '../src/store/connection.js';

const connectionString = process.env.DATABASE_URL;
if (!connectionString) {
  console.error('DATABASE_URL is required. Use your Supabase Postgres connection string.');
  process.exit(1);
}

const schemaPath = fileURLToPath(new URL('../src/store/schema.sql', import.meta.url));
const sql = await readFile(schemaPath, 'utf8');
const pool = new pg.Pool(pgPoolConfig(connectionString));

try {
  await pool.query(sql);
  console.log('ParkMate database schema is ready.');
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  if (message.includes('tenant/user') && message.includes('not found')) {
    console.error(
      'Supabase could not find this project on the shared pooler. Copy the Session pooler URI from the dashboard Connect dialog, make sure the project is not paused, and confirm the aws-0/aws-1 host exactly.',
    );
    process.exitCode = 1;
  } else {
    throw error;
  }
} finally {
  await pool.end();
}
