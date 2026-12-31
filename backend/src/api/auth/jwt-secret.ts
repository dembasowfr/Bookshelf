import { randomBytes } from 'crypto';

let ephemeralJwtSecret: string | null = null;
let ephemeralSessionSecret: string | null = null;

export function getJwtSecret(): string {
  if (process.env.JWT_SECRET && process.env.JWT_SECRET.trim().length > 0) {
    return process.env.JWT_SECRET;
  }
  if (!ephemeralJwtSecret) {
    ephemeralJwtSecret = randomBytes(32).toString('hex');
  }
  return ephemeralJwtSecret;
}

export function getSessionSecret(): string {
  if (
    process.env.SESSION_SECRET &&
    process.env.SESSION_SECRET.trim().length > 0
  ) {
    return process.env.SESSION_SECRET;
  }
  if (!ephemeralSessionSecret) {
    ephemeralSessionSecret = randomBytes(32).toString('hex');
  }
  return ephemeralSessionSecret;
}
