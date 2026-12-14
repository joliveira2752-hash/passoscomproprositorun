import { SectionPlaceholder } from '@/components/SectionPlaceholder'

/** Páginas públicas que ganham conteúdo nas próximas fases. */
function PublicPage({ title, description, eyebrow }: { title: string; description?: string; eyebrow?: string }) {
  return (
    <div className="container-page py-10 sm:py-16">
      <SectionPlaceholder title={title} description={description} eyebrow={eyebrow} />
    </div>
  )
}

export const CommunityPage = () => <PublicPage eyebrow="Quem somos" title="Nossa comunidade" />
export const PublicAgendaPage = () => <PublicPage eyebrow="Encontros" title="Agenda" description="Treinos coletivos, longões e corridas de rua." />
export const PublicGalleryPage = () => <PublicPage eyebrow="Momentos" title="Galeria" />
export const PublicAchievementsPage = () => <PublicPage eyebrow="Superação" title="Conquistas" />
export const PublicMembersPage = () => <PublicPage eyebrow="Pessoas" title="Integrantes" />
