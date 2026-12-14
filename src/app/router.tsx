import { lazy, Suspense, type ComponentType } from 'react'
import { createBrowserRouter, Outlet, ScrollRestoration } from 'react-router-dom'
import { PageSkeleton } from '@/components/ui'
import { PublicLayout } from './layouts/PublicLayout'
import { NotFoundPage } from '@/pages/StatusPages'
import { HomePage } from '@/pages/public/HomePage'

/** Carregamento sob demanda por ambiente (o visitante não baixa o admin). */
function lazyNamed<M extends Record<string, ComponentType>>(loader: () => Promise<M>, name: keyof M) {
  return lazy(() => loader().then((m) => ({ default: m[name] as ComponentType })))
}

const pub = () => import('@/pages/public/placeholders')
const mem = () => import('@/pages/member/placeholders')
const adm = () => import('@/pages/admin/placeholders')

const MemberLayout = lazyNamed(() => import('./layouts/MemberLayout'), 'MemberLayout')
const AdminLayout = lazyNamed(() => import('./layouts/AdminLayout'), 'AdminLayout')

const P = {
  Community: lazyNamed(pub, 'CommunityPage'),
  Agenda: lazyNamed(pub, 'PublicAgendaPage'),
  Gallery: lazyNamed(pub, 'PublicGalleryPage'),
  Achievements: lazyNamed(pub, 'PublicAchievementsPage'),
  Members: lazyNamed(pub, 'PublicMembersPage'),
  Participate: lazyNamed(pub, 'ParticipatePage'),
  Login: lazyNamed(pub, 'LoginPage'),
  Terms: lazyNamed(pub, 'TermsPage'),
  Privacy: lazyNamed(pub, 'PrivacyPage'),
}
const M = {
  Dashboard: lazyNamed(mem, 'MemberDashboardPage'),
  Register: lazyNamed(mem, 'RegisterActivityPage'),
  History: lazyNamed(mem, 'ActivityHistoryPage'),
  Agenda: lazyNamed(mem, 'MemberAgendaPage'),
  Ranking: lazyNamed(mem, 'MemberRankingPage'),
  Challenges: lazyNamed(mem, 'MemberChallengesPage'),
  Achievements: lazyNamed(mem, 'MemberAchievementsPage'),
  Wall: lazyNamed(mem, 'WallPage'),
  Notifications: lazyNamed(mem, 'NotificationsPage'),
  Profile: lazyNamed(mem, 'ProfilePage'),
}
const A = {
  Dashboard: lazyNamed(adm, 'AdminDashboardPage'),
  Requests: lazyNamed(adm, 'RequestsPage'),
  Members: lazyNamed(adm, 'MembersAdminPage'),
  Admins: lazyNamed(adm, 'AdminsPage'),
  Events: lazyNamed(adm, 'EventsAdminPage'),
  Activities: lazyNamed(adm, 'ActivitiesAdminPage'),
  Challenges: lazyNamed(adm, 'ChallengesAdminPage'),
  Achievements: lazyNamed(adm, 'AchievementsAdminPage'),
  Ranking: lazyNamed(adm, 'RankingAdminPage'),
  Gallery: lazyNamed(adm, 'GalleryAdminPage'),
  Posts: lazyNamed(adm, 'PostsAdminPage'),
  Audit: lazyNamed(adm, 'AuditPage'),
  Settings: lazyNamed(adm, 'SettingsPage'),
}

function Page({ C }: { C: ComponentType }) {
  return (
    <Suspense fallback={<div className="container-page py-10"><PageSkeleton /></div>}>
      <C />
    </Suspense>
  )
}

function Root() {
  return (
    <>
      <ScrollRestoration />
      <Outlet />
    </>
  )
}

/*
 * Guardas de rota (seção 4) — implementadas na Fase 2:
 *  /app   exige sessão + membership_status = 'approved'
 *  /admin exige papel organizer+ e a permissão de cada página (403 caso contrário)
 */
export const router = createBrowserRouter([
  {
    element: <Root />,
    children: [
      {
        path: '/',
        element: <PublicLayout />,
        children: [
          { index: true, element: <HomePage /> },
          { path: 'comunidade', element: <Page C={P.Community} /> },
          { path: 'agenda', element: <Page C={P.Agenda} /> },
          { path: 'galeria', element: <Page C={P.Gallery} /> },
          { path: 'conquistas', element: <Page C={P.Achievements} /> },
          { path: 'integrantes', element: <Page C={P.Members} /> },
          { path: 'participar', element: <Page C={P.Participate} /> },
          { path: 'entrar', element: <Page C={P.Login} /> },
          { path: 'termos', element: <Page C={P.Terms} /> },
          { path: 'privacidade', element: <Page C={P.Privacy} /> },
          { path: '*', element: <NotFoundPage /> },
        ],
      },
      {
        path: '/app',
        element: <Page C={MemberLayout} />,
        children: [
          { index: true, element: <Page C={M.Dashboard} /> },
          { path: 'registrar', element: <Page C={M.Register} /> },
          { path: 'historico', element: <Page C={M.History} /> },
          { path: 'agenda', element: <Page C={M.Agenda} /> },
          { path: 'ranking', element: <Page C={M.Ranking} /> },
          { path: 'desafios', element: <Page C={M.Challenges} /> },
          { path: 'conquistas', element: <Page C={M.Achievements} /> },
          { path: 'mural', element: <Page C={M.Wall} /> },
          { path: 'notificacoes', element: <Page C={M.Notifications} /> },
          { path: 'perfil', element: <Page C={M.Profile} /> },
          { path: '*', element: <NotFoundPage /> },
        ],
      },
      {
        path: '/admin',
        element: <Page C={AdminLayout} />,
        children: [
          { index: true, element: <Page C={A.Dashboard} /> },
          { path: 'solicitacoes', element: <Page C={A.Requests} /> },
          { path: 'integrantes', element: <Page C={A.Members} /> },
          { path: 'administradores', element: <Page C={A.Admins} /> },
          { path: 'eventos', element: <Page C={A.Events} /> },
          { path: 'atividades', element: <Page C={A.Activities} /> },
          { path: 'desafios', element: <Page C={A.Challenges} /> },
          { path: 'conquistas', element: <Page C={A.Achievements} /> },
          { path: 'ranking', element: <Page C={A.Ranking} /> },
          { path: 'galeria', element: <Page C={A.Gallery} /> },
          { path: 'publicacoes', element: <Page C={A.Posts} /> },
          { path: 'auditoria', element: <Page C={A.Audit} /> },
          { path: 'configuracoes', element: <Page C={A.Settings} /> },
          { path: '*', element: <NotFoundPage /> },
        ],
      },
    ],
  },
])
