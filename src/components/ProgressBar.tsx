export function ProgressBar({ percent, label }: { percent: number; label: string }) {
  const p = Math.max(0, Math.min(100, percent))
  return (
    <div role="progressbar" aria-valuenow={Math.round(p)} aria-valuemin={0} aria-valuemax={100} aria-label={label}
      className="h-3 w-full overflow-hidden rounded-full bg-surface-2">
      <div className="h-full rounded-full bg-gold transition-[width]" style={{ width: `${p}%` }} />
    </div>
  )
}
