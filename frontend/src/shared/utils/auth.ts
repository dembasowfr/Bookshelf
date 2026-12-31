const PLACEHOLDER_CLIENT_IDS = new Set([
  '',
  'empty',
  'google_client_id',
  'your_google_oauth_client_id',
  'replace_with_google_oauth_client_id',
  'gauth_client_id',
]);

export function getGoogleClientId(): string {
  return (import.meta.env.VITE_GOOGLE_CLIENT_ID || '').trim();
}

export function isGoogleAuthEnabled(): boolean {
  const clientId = getGoogleClientId();
  if (PLACEHOLDER_CLIENT_IDS.has(clientId.toLowerCase())) {
    return false;
  }
  return clientId.endsWith('.apps.googleusercontent.com');
}
