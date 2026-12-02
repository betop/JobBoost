import api from "./api";

export interface LoginCredentials {
  email: string;
  password: string;
}

export interface RegisterCredentials {
  name: string;
  email: string;
  password: string;
}

export interface LoginResponse {
  token: string;
  admin: {
    id: string;
    email: string;
    name: string;
    type: "admin" | "super_admin";
  };
}

// Prefix of the login error returned for self-registered accounts that have not confirmed their email
export const EMAIL_NOT_VERIFIED_PREFIX = "EMAIL_NOT_VERIFIED";

export const authService = {
  login: async (credentials: LoginCredentials): Promise<LoginResponse> => {
    const response = await api.post("/auth/login", credentials);
    return response.data;
  },

  register: async (credentials: RegisterCredentials): Promise<{ message: string }> => {
    const response = await api.post("/auth/register", credentials);
    return response.data;
  },

  // Always resolves with the same generic message whether or not the email exists
  forgotPassword: async (email: string): Promise<{ ok: boolean; message: string }> => {
    const response = await api.post("/auth/forgot-password", { email });
    return response.data;
  },

  resetPassword: async (token: string, newPassword: string): Promise<{ ok: boolean; message: string }> => {
    const response = await api.post("/auth/reset-password", { token, new_password: newPassword });
    return response.data;
  },

  verifyEmail: async (token: string): Promise<{ ok: boolean; message: string }> => {
    const response = await api.post("/auth/verify-email", { token });
    return response.data;
  },

  // Always resolves with the same generic message whether or not the email exists
  resendVerification: async (email: string): Promise<{ ok: boolean; message: string }> => {
    const response = await api.post("/auth/resend-verification", { email });
    return response.data;
  },

  logout: () => {
    localStorage.removeItem("admin_token");
  },

  getStoredToken: () => {
    return localStorage.getItem("admin_token");
  },

  setToken: (token: string) => {
    localStorage.setItem("admin_token", token);
  },

  getMe: async (): Promise<{ id: string; email: string; name: string; type: "admin" | "super_admin" }> => {
    const response = await api.get("/auth/me");
    return response.data;
  },
};
