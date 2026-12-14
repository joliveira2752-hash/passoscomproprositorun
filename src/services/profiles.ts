import { requireSupabase } from '@/lib/supabase'
import type { Tables } from '@/types/database.types'
import type { Permission } from '@/lib/constants'

export type MyProfile = Tables<'profiles'>
export type MembershipRequest = Pick<
  Tables<'membership_requests'>,
  'id' | 'status' | 'message' | 'rejection_reason' | 'reviewed_at' | 'created_at'
>

export interface PublicSettings {
  community_name: string
  tagline: string
  city: string
  logo_path: string | null
  hero_image_path: string | null
  about_text: string | null
  social_links: Record<string, string>
  whatsapp: string | null
  participation_rules: string | null
  privacy_policy: string | null
  terms_text: string | null
  terms_version: string
  allow_reapply: boolean
  public_ranking_enabled: boolean
  public_members_enabled: boolean
}

export async function getMyProfile(): Promise<MyProfile | null> {
  const { data, error } = await requireSupabase().rpc('get_my_profile')
  if (error) throw error
  return data?.[0] ?? null
}

export async function getMyPermissions(): Promise<Permission[]> {
  const { data, error } = await requireSupabase().rpc('get_my_permissions')
  if (error) throw error
  return (data ?? []) as Permission[]
}

export async function getMyLatestRequest(userId: string): Promise<MembershipRequest | null> {
  const { data, error } = await requireSupabase()
    .from('membership_requests')
    .select('id, status, message, rejection_reason, reviewed_at, created_at')
    .eq('user_id', userId)
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle()
  if (error) throw error
  return data
}

export async function getPublicSettings(): Promise<PublicSettings> {
  const { data, error } = await requireSupabase().rpc('get_public_settings')
  if (error) throw error
  return data as unknown as PublicSettings
}

export interface ProfileUpdate {
  full_name: string
  phone: string | null
  city: string | null
  bio: string | null
  show_public_profile: boolean
  show_in_ranking: boolean
  photo_consent: boolean
}

export async function updateMyProfile(userId: string, values: ProfileUpdate): Promise<void> {
  const { error } = await requireSupabase().from('profiles').update(values).eq('id', userId)
  if (error) throw error
}

export async function acceptTerms(): Promise<void> {
  const { error } = await requireSupabase().rpc('accept_terms')
  if (error) throw error
}

export async function reapplyMembership(message: string): Promise<void> {
  const { error } = await requireSupabase().rpc('reapply_membership', { p_message: message })
  if (error) throw error
}

// --- Avatares (bucket privado: URL assinada de curta duração) ---------------------

const AVATAR_URL_TTL = 60 * 60

export async function getAvatarUrl(path: string | null | undefined): Promise<string | null> {
  if (!path) return null
  const { data, error } = await requireSupabase().storage.from('avatars').createSignedUrl(path, AVATAR_URL_TTL)
  if (error) return null
  return data.signedUrl
}

export async function uploadAvatar(userId: string, file: Blob): Promise<string> {
  const client = requireSupabase()
  const path = `${userId}/avatar-${Date.now()}.webp`
  const { error } = await client.storage.from('avatars').upload(path, file, { contentType: 'image/webp', upsert: true })
  if (error) throw error
  const { error: updateError } = await client.from('profiles').update({ avatar_path: path }).eq('id', userId)
  if (updateError) throw updateError
  return path
}

// --- LGPD ---------------------------------------------------------------------------
export async function exportMyData(): Promise<string> {
  const { data, error } = await requireSupabase().rpc('export_my_data')
  if (error) throw error
  return JSON.stringify(data, null, 2)
}
export async function requestAccountDeletion(reason: string): Promise<void> {
  const { error } = await requireSupabase().rpc('request_account_deletion', { p_reason: reason || undefined })
  if (error) throw error
}
