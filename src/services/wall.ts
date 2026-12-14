import { requireSupabase } from '@/lib/supabase'
import type { Functions } from '@/types/database.types'
import type { Page } from './members'

export type PostRow = NonNullable<Functions<'list_posts'>['Returns']>[number]
export type CommentRow = NonNullable<Functions<'list_comments'>['Returns']>[number]
export type ReportRow = NonNullable<Functions<'list_reports'>['Returns']>[number]
export interface FeatureFlags { member_posts_enabled: boolean; comments_enabled: boolean }

export async function getFeatureFlags(): Promise<FeatureFlags> {
  const { data, error } = await requireSupabase().rpc('get_feature_flags')
  if (error) throw error
  const j = (data ?? {}) as Record<string, unknown>
  return { member_posts_enabled: j.member_posts_enabled === true, comments_enabled: j.comments_enabled === true }
}

export async function setCommunityFeatures(memberPosts: boolean, comments: boolean): Promise<void> {
  const { error } = await requireSupabase().rpc('set_community_features', { p_member_posts: memberPosts, p_comments: comments })
  if (error) throw error
}

export async function listPosts(scope: 'feed' | 'moderation', page: number, pageSize: number, type?: string): Promise<Page<PostRow>> {
  const { data, error } = await requireSupabase().rpc('list_posts', {
    p_scope: scope, p_type: type, p_limit: pageSize, p_offset: (page - 1) * pageSize,
  })
  if (error) throw error
  const rows = data ?? []
  return { rows, total: Number(rows[0]?.total_count ?? 0) }
}

export async function listComments(postId: string): Promise<CommentRow[]> {
  const { data, error } = await requireSupabase().rpc('list_comments', { p_post_id: postId })
  if (error) throw error
  return data ?? []
}

/** O banco força autor, visibilidade, status e caminho da imagem (nunca confia no navegador). */
export async function createPost(input: {
  authorId: string; title: string; content: string; postType: string; visibility: string; image?: Blob | null; consent: boolean
}): Promise<void> {
  const sb = requireSupabase()
  let imagePath: string | null = null
  if (input.image) {
    const isPublic = input.visibility === 'public'
    imagePath = `posts/${isPublic ? '' : `${input.authorId}/`}${crypto.randomUUID()}.webp`
    const { error: upErr } = await sb.storage.from(isPublic ? 'public-media' : 'private-media').upload(imagePath, input.image, { contentType: 'image/webp' })
    if (upErr) throw upErr
  }
  const { error } = await sb.from('posts').insert({
    author_id: input.authorId, title: input.title || null, content: input.content, post_type: input.postType,
    visibility: input.visibility, image_path: imagePath, photo_consent_confirmed: input.consent,
  })
  if (error) throw error
}

export async function postImageUrl(path: string, isPublic: boolean): Promise<string> {
  const sb = requireSupabase()
  if (isPublic) return sb.storage.from('public-media').getPublicUrl(path).data.publicUrl
  const { data, error } = await sb.storage.from('private-media').createSignedUrl(path, 300)
  if (error) throw error
  return data.signedUrl
}

export async function addComment(postId: string, authorId: string, content: string): Promise<void> {
  const { error } = await requireSupabase().from('post_comments').insert({ post_id: postId, author_id: authorId, content })
  if (error) throw error
}

export async function deleteComment(id: string): Promise<void> {
  const { error } = await requireSupabase().from('post_comments').delete().eq('id', id)
  if (error) throw error
}

export async function reportContent(target: { postId?: string; commentId?: string }, reason: string): Promise<void> {
  const { error } = await requireSupabase().rpc('report_content', { p_post_id: target.postId, p_comment_id: target.commentId, p_reason: reason })
  if (error) throw error
}

export async function moderatePost(id: string, status: 'published' | 'hidden' | 'removed', reason: string): Promise<void> {
  const { error } = await requireSupabase().rpc('moderate_post', { p_id: id, p_status: status, p_reason: reason })
  if (error) throw error
}

export async function moderateComment(id: string, status: 'published' | 'hidden' | 'removed', reason: string): Promise<void> {
  const { error } = await requireSupabase().rpc('moderate_comment', { p_id: id, p_status: status, p_reason: reason })
  if (error) throw error
}

export async function listReports(status: 'open' | 'resolved'): Promise<ReportRow[]> {
  const { data, error } = await requireSupabase().rpc('list_reports', { p_status: status })
  if (error) throw error
  return data ?? []
}

export async function resolveReport(id: string): Promise<void> {
  const { error } = await requireSupabase().rpc('resolve_report', { p_id: id })
  if (error) throw error
}
