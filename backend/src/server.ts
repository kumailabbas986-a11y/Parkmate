import { config } from './config.js';
import { createApp } from './app.js';

const { app, repository } = createApp();
const server = app.listen(config.port, () => {
  console.log(
    `ParkMate API listening on http://localhost:${config.port} (${config.databaseUrl ? 'Supabase PostgreSQL' : 'in-memory store'}, ${config.paymentProvider} payments)`,
  );
});

async function shutdown(signal: string) {
  console.log(`${signal} received, shutting down`);
  server.close(async () => {
    await repository.close();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}

process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
