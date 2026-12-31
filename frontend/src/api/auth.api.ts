import { API } from '.';

const PATH = '/auth';

export interface SignUpPayload {
  firstName: string;
  lastName: string;
  email: string;
  password: string;
}

export interface SignInPayload {
  email: string;
  password: string;
}

export const authAPI = {
  login: async () => {
    return await API.post(`${PATH}/login`);
  },
  signUp: async (payload: SignUpPayload) => {
    return await API.post(`${PATH}/signup`, payload);
  },
  signIn: async (payload: SignInPayload) => {
    return await API.post(`${PATH}/signin`, payload);
  },
  logout: async () => {
    return await API.post(`${PATH}/logout`);
  },
  fetchUser: async () => {
    return await API.get(`${PATH}/user`);
  },
};
