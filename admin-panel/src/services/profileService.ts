import api from "./api";

export interface Certification {
  id?: string;
  name?: string;
  issuer?: string;
  date?: string;
  /** Optional link (e.g. credential verification) shown on the resume */
  url?: string;
}

export interface Profile {
  id: string;
  full_name: string;
  /** Admin-only label to tell profiles with the same name apart; never sent to the AI */
  tag?: string | null;
  email: string;
  phone?: string;
  location?: string;
  linkedin?: string;
  github?: string;
  job_category?: string;
  resume_template?: number;
  created_at: string;
  updated_at?: string | null;
  created_by?: string | null;
  created_by_name?: string | null;
  hide?: boolean;
  billing_admin_id?: string | null;
  billing_admin_name?: string | null;
  is_approved: boolean;
  include_key_projects: boolean;
  include_certifications: boolean;
  include_achievements: boolean;
  use_legacy_api: boolean;
  block_lead_roles: boolean;
  /** Reject a job URL this profile already generated for (default true) */
  check_duplicate_url?: boolean | null;
  tailor_job_title: boolean;
  allowed_languages: string;
  /** Spoken languages for the resume Languages section, comma separated */
  spoken_languages?: string | null;
  /** Section/item visibility (see utils/resumeSections.ts); null = defaults */
  resume_sections?: Partial<Record<string, boolean | number>> | null;
  /** Exact number of key projects to generate (1-10); 0 or null = Auto (AI decides) */
  key_projects_count?: number | null;
  /** Exact number of AI-generated certifications (1-10); ignored when manual certifications exist. 0 or null = Auto */
  certifications_count?: number | null;
  /** Exact number of leadership / entrepreneurial items (1-10); 0 or null = Auto */
  leadership_count?: number | null;
  ai_model?: string;
  certifications?: Certification[];
  default_compensation?: string;
  education: Education[];
  work_experience: WorkExperience[];
}

export interface Education {
  id?: string;
  university?: string;
  degree: string;
  field_of_study: string;
  start_date: string;
  end_date?: string;
  location?: string;
}

export interface WorkExperience {
  id?: string;
  job_title: string;
  company?: string;
  employment_type?: string;
  location?: string;
  start_date: string;
  end_date?: string;
  is_current?: boolean;
}

export interface CreateProfileInput {
  full_name: string;
  /** Admin-only label (max 40 chars); send "" to clear on update */
  tag?: string;
  email: string;
  phone?: string;
  location?: string;
  linkedin?: string;
  github?: string;
  job_category?: string;
  resume_template?: number;
  education: Omit<Education, "id">[];
  work_experience: Omit<WorkExperience, "id">[];
  include_key_projects?: boolean;
  include_certifications?: boolean;
  include_achievements?: boolean;
  use_legacy_api?: boolean;
  block_lead_roles?: boolean;
  check_duplicate_url?: boolean;
  tailor_job_title?: boolean;
  allowed_languages?: string;
  spoken_languages?: string;
  resume_sections?: Partial<Record<string, boolean | number>>;
  /** 0 = Auto, 1-10 = exact count */
  key_projects_count?: number;
  /** 0 = Auto, 1-10 = exact count (AI-generated certifications only) */
  certifications_count?: number;
  /** 0 = Auto, 1-10 = exact count */
  leadership_count?: number;
  ai_model?: string;
  certifications?: Certification[];
  clear_certifications?: boolean;
  /** Edit only: fields to clear (set to null). Xano treats "" like null, so an empty value alone means "unchanged" */
  clear_fields?: Array<"phone" | "location" | "linkedin" | "github" | "tag">;
  default_compensation?: string;
  billing_admin_id?: string;
}

/** Max length of the admin-only profile tag (enforced by the API too) */
export const PROFILE_TAG_MAX_LENGTH = 40;

/** "Name (tag)" when the profile has a tag, otherwise just the name */
export function profileDisplayName(p: { full_name?: string | null; tag?: string | null }): string {
  const name = p.full_name || "";
  const tag = (p.tag || "").trim();
  return tag ? `${name} (${tag})` : name;
}

export const profileService = {
  getAll: async (): Promise<Profile[]> => {
    const response = await api.get("/profiles");
    return response.data;
  },

  getById: async (id: string): Promise<Profile> => {
    const response = await api.get(`/profiles/${id}`);
    return response.data;
  },

  create: async (profile: CreateProfileInput): Promise<Profile> => {
    const response = await api.post("/profiles", profile);
    return response.data;
  },

  update: async (id: string, profile: Partial<CreateProfileInput>): Promise<Profile> => {
    const response = await api.put(`/profiles/${id}`, profile);
    return response.data;
  },

  delete: async (id: string): Promise<void> => {
    await api.delete(`/profiles/${id}`);
  },

  approve: async (id: string, is_approved: boolean): Promise<Profile> => {
    const response = await api.patch(`/profiles/${id}/approve`, { is_approved });
    return response.data;
  },
};
