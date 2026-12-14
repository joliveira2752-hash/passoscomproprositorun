import type { ReactNode } from 'react'
import { BrandLogo } from '@/components/Brand'

export function AuthShell({ title, subtitle, children, footer }: { title: string; subtitle?: ReactNode; children: ReactNode; footer?: ReactNode }) {
  return (
    <div className="brand-backdrop">
      <div className="container-page grid place-items-center py-10 sm:py-16">
        <div className="w-full max-w-md">
          <div className="mb-6 flex flex-col items-center text-center">
            <BrandLogo className="h-20 w-20" alt="" />
            <h1 className="mt-4 text-3xl text-text">{title}</h1>
            {subtitle && <p className="mt-2 text-sm text-muted">{subtitle}</p>}
          </div>
          <div className="rounded-card border border-border bg-surface p-5 shadow-card sm:p-6">{children}</div>
          {footer && <div className="mt-5 text-center text-sm text-muted">{footer}</div>}
        </div>
      </div>
    </div>
  )
}
