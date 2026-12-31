import axios from 'axios';

const rawApiBaseUrl =
  import.meta.env.VITE_API_BASE_URL || 'http://localhost:5001/api';
const normalizedApiBaseUrl = /^https?:\/\//i.test(rawApiBaseUrl)
  ? rawApiBaseUrl.replace(/\/+$/, '')
  : `${rawApiBaseUrl.includes('localhost') ? 'http' : 'https'}://${rawApiBaseUrl.replace(/\/+$/, '')}`;

let inMemoryAuthToken: string | null = null;

export function setAuthToken(token: string | null) {
  inMemoryAuthToken = token;
}

export const API = axios.create({
  baseURL: normalizedApiBaseUrl.endsWith('/api')
    ? normalizedApiBaseUrl
    : `${normalizedApiBaseUrl}/api`,
  timeout: 1000 * 60,
  withCredentials: true,
});

API.interceptors.request.use((req) => {
  req.headers['X-Requested-With'] = 'XMLHttpRequest';
  if (inMemoryAuthToken) {
    req.headers['authorization'] = `Bearer ${inMemoryAuthToken}`;
  }

  return req;
});

export { authAPI } from './auth.api';
export { userAPI } from './user.api';
export { bookAPI } from './book.api';
export { bookshelfAPI } from './bookshelf.api';
