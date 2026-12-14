import {
  Award, BarChart3, Bell, CalendarDays, ClipboardCheck, Flag, History, Image, LayoutDashboard, Megaphone,
  MessageSquare, PlusCircle, ScrollText, Settings, ShieldCheck, Trophy, User, UserPlus, Users, Trash2, type LucideIcon } from 'lucide-react'
import type { Permission, Role } from '@/lib/constants'

export interface NavItem {
  to: string
  label: string
  icon?: LucideIcon
  /** Rota "index": só fica ativa no caminho exato. */
  end?: boolean
}

/** Regra de acesso de uma página do admin (aplicada pela guarda na Fase 2). */
export interface AdminAccess {
  minRole?: Role
  anyPermission?: Permission[]
}
export interface AdminNavItem extends NavItem { access: AdminAccess }

// --- Site público ---------------------------------------------------------------
export const publicNav: NavItem[] = [
  { to: '/', label: 'Início', end: true },
  { to: '/comunidade', label: 'Nossa comunidade' },
  { to: '/agenda', label: 'Agenda' },
  { to: '/galeria', label: 'Galeria' },
  { to: '/conquistas', label: 'Conquistas' },
  { to: '/integrantes', label: 'Integrantes' },
]

// --- Área dos membros -----------------------------------------------------------
export const memberNav: NavItem[] = [
  { to: '/app', label: 'Meu painel', icon: LayoutDashboard, end: true },
  { to: '/app/registrar', label: 'Registrar corrida', icon: PlusCircle },
  { to: '/app/historico', label: 'Histórico', icon: History },
  { to: '/app/agenda', label: 'Agenda e presenças', icon: CalendarDays },
  { to: '/app/ranking', label: 'Ranking', icon: BarChart3 },
  { to: '/app/desafios', label: 'Desafios', icon: Flag },
  { to: '/app/conquistas', label: 'Conquistas', icon: Award },
  { to: '/app/mural', label: 'Mural', icon: MessageSquare },
  { to: '/app/notificacoes', label: 'Notificações', icon: Bell },
  { to: '/app/perfil', label: 'Meu perfil', icon: User },
]

/** Barra inferior do celular: 4 atalhos + "Mais". */
export const memberBottomNav: NavItem[] = [
  { to: '/app', label: 'Painel', icon: LayoutDashboard, end: true },
  { to: '/app/registrar', label: 'Registrar', icon: PlusCircle },
  { to: '/app/agenda', label: 'Agenda', icon: CalendarDays },
  { to: '/app/ranking', label: 'Ranking', icon: BarChart3 },
]

// --- Painel administrativo ------------------------------------------------------
export const adminNav: AdminNavItem[] = [
  { to: '/admin', label: 'Dashboard', icon: LayoutDashboard, end: true, access: { minRole: 'organizer' } },
  { to: '/admin/solicitacoes', label: 'Solicitações', icon: UserPlus, access: { anyPermission: ['members.approve'] } },
  { to: '/admin/integrantes', label: 'Integrantes', icon: Users, access: { anyPermission: ['members.manage'] } },
  { to: '/admin/exclusoes', label: 'Pedidos de exclusão', icon: Trash2, access: { anyPermission: ['members.manage'] } },
  { to: '/admin/administradores', label: 'Administradores e permissões', icon: ShieldCheck, access: { minRole: 'admin' } },
  { to: '/admin/eventos', label: 'Eventos e presenças', icon: CalendarDays, access: { anyPermission: ['events.manage', 'attendance.manage'] } },
  { to: '/admin/atividades', label: 'Atividades e aprovações', icon: ClipboardCheck, access: { anyPermission: ['activities.review', 'activities.register_for_others'] } },
  { to: '/admin/desafios', label: 'Desafios', icon: Flag, access: { anyPermission: ['challenges.manage'] } },
  { to: '/admin/conquistas', label: 'Conquistas', icon: Trophy, access: { anyPermission: ['challenges.manage'] } },
  { to: '/admin/ranking', label: 'Ranking', icon: BarChart3, access: { minRole: 'organizer' } },
  { to: '/admin/galeria', label: 'Galeria', icon: Image, access: { anyPermission: ['gallery.manage'] } },
  { to: '/admin/publicacoes', label: 'Publicações e comunicados', icon: Megaphone, access: { anyPermission: ['posts.moderate'] } },
  { to: '/admin/auditoria', label: 'Auditoria', icon: ScrollText, access: { minRole: 'admin' } },
  { to: '/admin/configuracoes', label: 'Configurações', icon: Settings, access: { anyPermission: ['settings.manage'] } },
]
