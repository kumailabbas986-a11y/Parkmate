import type { PoolConfig } from 'pg';

const localHosts = new Set(['localhost', '127.0.0.1', '::1']);

export function pgPoolConfig(connectionString: string): PoolConfig {
  const url = new URL(connectionString);
  const sslmode = url.searchParams.get('sslmode');
  url.searchParams.delete('sslmode');

  // pg 8.19+ treats sslmode=require as verify-full, and the connection string
  // overrides the explicit ssl option. Strip it and manage TLS here instead.
  const useSsl = sslmode ? sslmode !== 'disable' : !localHosts.has(url.hostname);
  const ssl = useSsl
    ? { rejectUnauthorized: sslmode === 'verify-full' || sslmode === 'verify-ca' }
    : undefined;

  return { connectionString: url.toString(), ssl };
}
