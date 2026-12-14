import { lazy, Suspense, type ComponentType } from 'react'
import { createBrowserRouter, Outlet, ScrollRestoration } from 'react-router-dom'
import { PageSkeleton } from '@/components/ui'
import { RequireAccess, RequireApproved, RequireAuth, RequireStaff } from '@/components/guards'
import { adminNav } from './navigation'
import { ForbiddenPage } from '@/pages/StatusPages'
import { PublicLayout } from './layouts/PublicLayout'
import { NotFoundPage } from '@/pages/StatusPages'
import { HomePage } from '@/pages/public/HomePage'

/** Carregamento sob demanda por ambiente (o visitante não baixa o admin). */
function lazyNamed<M extends Record<string, ComponentType>>(loader: () => Promise<M>, name: keyof M) {
  return lazy(() => loader().then((m) => ({ default: m[name] as ComponentType })))
}

const pub = () => import('@/pages/public/PublicPages')
const memWall = () => import('@/pages/member/WallPage')
const admDash = () => import('@/pages/admin/AdminDashboardPage')
const admSettings = () => import('@/pages/admin/SettingsPage')
const admGallery = () => import('@/pages/admin/GalleryAdminPage')
const admPosts = () => import('@/pages/admin/PostsAdminPage')

const auth = () => import('@/pages/auth/LoginPage')
const signup = () => import('@/pages/auth/SignUpPage')
const pwd = () => import('@/pages/auth/PasswordPages')
const status = () => import('@/pages/auth/StatusPage')
const legal = () => import('@/pages/auth/LegalPages')
const memAct = () => import('@/pages/member/RegisterActivityPage')
const memHist = () => import('@/pages/member/ActivityHistoryPage')
const memRank = () => import('@/pages/member/MemberRankingPage')
const memDash = () => import('@/pages/member/MemberDashboardPage')
const admAct = () => import('@/pages/admin/ActivitiesAdminPage')
const admRank = () => import('@/pages/admin/RankingAdminPage')
const memAgenda = () => import('@/pages/member/MemberAgendaPage')
const admEvents = () => import('@/pages/admin/EventsAdminPage')
const memChall = () => import('@/pages/member/MemberChallengesPage')
const memAch = () => import('@/pages/member/MemberAchievementsPage')
const admChall = () => import('@/pages/admin/ChallengesAdminPage')
const admAch = () => import('@/pages/admin/AchievementsAdminPage')
const memNotif = () => import('@/pages/member/NotificationsPage')
const memProfile = () => import('@/pages/member/ProfilePage')
const admReq = () => import('@/pages/admin/RequestsPage')
const admMem = () => import('@/pages/admin/MembersAdminPage')
const admAdm = () => import('@/pages/admin/AdminsPage')
const admDel = () => import('@/pages/admin/DeletionsPage')
const admAudit = () => import('@/pages/admin/AuditPage')

const MemberLayout = lazyNamed(() => import('./layouts/MemberLayout'), 'MemberLayout')
const AdminLayout = lazyNamed(() => import('./layouts/AdminLayout'), 'AdminLayout')

const P = {
  Community: lazyNamed(pub, 'CommunityPage'),
  Agenda: lazyNamed(pub, 'PublicAgendaPage'),
  Gallery: lazyNamed(pub, 'PublicGalleryPage'),
  Achievements: lazyNamed(pub, 'PublicAchievementsPage'),
  Members: lazyNamed(pub, 'PublicMembersPage'),
  Participate: lazyNamed(signup, 'SignUpPage'),
  Login: lazyNamed(auth, 'LoginPage'),
  Forgot: lazyNamed(pwd, 'ForgotPasswordPage'),
  Reset: lazyNamed(pwd, 'ResetPasswordPage'),
  Status: lazyNamed(status, 'StatusPage'),
  Terms: lazyNamed(legal, 'TermsPage'),
  Privacy: lazyNamed(legal, 'PrivacyPage'),
}
const M = {
  Dashboard: lazyNamed(memDash, 'MemberDashboardPage'),
  Register: lazyNamed(memAct, 'RegisterActivityPage'),
  History: lazyNamed(memHist, 'ActivityHistoryPage'),
  Agenda: lazyNamed(memAgenda, 'MemberAgendaPage'),
  Ranking: lazyNamed(memRank, 'MemberRankingPage'),
  Challenges: lazyNamed(memChall, 'MemberChallengesPage'),
  Achievements: lazyNamed(memAch, 'MemberAchievementsPage'),
  Wall: lazyNamed(memWall, 'WallPage'),
  Notifications: lazyNamed(memNotif, 'NotificationsPage'),
  Profile: lazyNamed(memProfile, 'ProfilePage'),
}
const A = {
  Dashboard: lazyNamed(admDash, 'AdminDashboardPage'),
  Requests: lazyNamed(admReq, 'RequestsPage'),
  Members: lazyNamed(admMem, 'MembersAdminPage'),
  Admins: lazyNamed(admAdm, 'AdminsPage'),
  Events: lazyNamed(admEvents, 'EventsAdminPage'),
  Activities: lazyNamed(admAct, 'ActivitiesAdminPage'),
  Challenges: lazyNamed(admChall, 'ChallengesAdminPage'),
  Achievements: lazyNamed(admAch, 'AchievementsAdminPage'),
  Ranking: lazyNamed(admRank, 'RankingAdminPage'),
  Gallery: lazyNamed(admGallery, 'GalleryAdminPage'),
  Posts: lazyNamed(admPosts, 'PostsAdminPage'),
  Deletions: lazyNamed(admDel, 'DeletionsPage'),
  Audit: lazyNamed(admAudit, 'AuditPage'),
  Settings: lazyNamed(admSettings, 'SettingsPage'),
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

/** Página do admin protegida pela regra da navegação (papel/permissão) → 403 se negada. */
function adminPage(path: string, C: ComponentType) {
  const item = adminNav.find((n) => n.to === path)
  const page = <Page C={C} />
  return item ? <RequireAccess access={item.access}>{page}</RequireAccess> : page
}

/*
 * Guardas de rota (seção 4):
 *  /app   exige sessão + membership_status = 'approved' (senão /status)
 *  /admin exige papel organizer+ e a regra de cada página (senão 403)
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
          { path: 'recuperar-senha', element: <Page C={P.Forgot} /> },
          { path: 'nova-senha', element: <Page C={P.Reset} /> },
          { path: 'termos', element: <Page C={P.Terms} /> },
          { path: 'privacidade', element: <Page C={P.Privacy} /> },
          { path: '403', element: <ForbiddenPage /> },
          { path: '*', element: <NotFoundPage /> },
        ],
      },
      {
        element: <RequireAuth />,
        children: [
          { path: '/status', element: <Page C={P.Status} /> },
          {
            element: <RequireApproved />,
            children: [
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
                element: <RequireStaff />,
                children: [
                  {
                    path: '/admin',
                    element: <Page C={AdminLayout} />,
                    children: [
                      { index: true, element: adminPage('/admin', A.Dashboard) },
                      { path: 'solicitacoes', element: adminPage('/admin/solicitacoes', A.Requests) },
                      { path: 'integrantes', element: adminPage('/admin/integrantes', A.Members) },
                      { path: 'administradores', element: adminPage('/admin/administradores', A.Admins) },
                      { path: 'eventos', element: adminPage('/admin/eventos', A.Events) },
                      { path: 'atividades', element: adminPage('/admin/atividades', A.Activities) },
                      { path: 'desafios', element: adminPage('/admin/desafios', A.Challenges) },
                      { path: 'conquistas', element: adminPage('/admin/conquistas', A.Achievements) },
                      { path: 'ranking', element: adminPage('/admin/ranking', A.Ranking) },
                      { path: 'galeria', element: adminPage('/admin/galeria', A.Gallery) },
                      { path: 'publicacoes', element: adminPage('/admin/publicacoes', A.Posts) },
                      { path: 'exclusoes', element: adminPage('/admin/exclusoes', A.Deletions) },
                      { path: 'auditoria', element: adminPage('/admin/auditoria', A.Audit) },
                      { path: 'configuracoes', element: adminPage('/admin/configuracoes', A.Settings) },
                      { path: '*', element: <NotFoundPage /> },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      },
    ],
  },
])
