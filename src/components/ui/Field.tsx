import {
  forwardRef, useId, type InputHTMLAttributes, type ReactNode, type SelectHTMLAttributes, type TextareaHTMLAttributes,
} from 'react'
import { cn } from '@/lib/cn'

const control =
  'w-full rounded-lg border border-border bg-surface-2 px-3 text-[15px] text-text placeholder:text-muted/70 ' +
  'transition-colors duration-200 focus:border-gold focus:outline-none focus:ring-1 focus:ring-gold ' +
  'disabled:opacity-60 aria-[invalid=true]:border-danger aria-[invalid=true]:ring-danger'

interface FieldShellProps {
  label: string
  htmlFor: string
  required?: boolean
  hint?: ReactNode
  error?: string
  children: ReactNode
  className?: string
}

/** Rótulo + controle + dica + erro, com ids ligados para leitores de tela. */
export function FieldShell({ label, htmlFor, required, hint, error, children, className }: FieldShellProps) {
  return (
    <div className={cn('space-y-1.5', className)}>
      <label htmlFor={htmlFor} className="block text-sm font-medium text-text">
        {label}
        {required && <span className="ml-0.5 text-gold" aria-hidden>*</span>}
      </label>
      {children}
      {hint && !error && <p id={`${htmlFor}-hint`} className="text-xs text-muted">{hint}</p>}
      {error && <p id={`${htmlFor}-error`} role="alert" className="text-xs text-danger">{error}</p>}
    </div>
  )
}

function describedBy(id: string, hint?: ReactNode, error?: string) {
  return [error ? `${id}-error` : null, hint && !error ? `${id}-hint` : null].filter(Boolean).join(' ') || undefined
}

interface CommonProps {
  label: string
  hint?: ReactNode
  error?: string
  containerClassName?: string
}

export const Input = forwardRef<HTMLInputElement, InputHTMLAttributes<HTMLInputElement> & CommonProps>(function Input(
  { label, hint, error, containerClassName, className, id, required, ...rest }, ref,
) {
  const auto = useId()
  const inputId = id ?? auto
  return (
    <FieldShell label={label} htmlFor={inputId} required={required} hint={hint} error={error} className={containerClassName}>
      <input
        ref={ref}
        id={inputId}
        required={required}
        aria-invalid={error ? true : undefined}
        aria-describedby={describedBy(inputId, hint, error)}
        className={cn(control, 'min-h-touch', className)}
        {...rest}
      />
    </FieldShell>
  )
})

export const Textarea = forwardRef<HTMLTextAreaElement, TextareaHTMLAttributes<HTMLTextAreaElement> & CommonProps>(
  function Textarea({ label, hint, error, containerClassName, className, id, required, rows = 4, ...rest }, ref) {
    const auto = useId()
    const inputId = id ?? auto
    return (
      <FieldShell label={label} htmlFor={inputId} required={required} hint={hint} error={error} className={containerClassName}>
        <textarea
          ref={ref}
          id={inputId}
          rows={rows}
          required={required}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(inputId, hint, error)}
          className={cn(control, 'py-2.5 leading-relaxed', className)}
          {...rest}
        />
      </FieldShell>
    )
  },
)

export const Select = forwardRef<HTMLSelectElement, SelectHTMLAttributes<HTMLSelectElement> & CommonProps>(
  function Select({ label, hint, error, containerClassName, className, id, required, children, ...rest }, ref) {
    const auto = useId()
    const inputId = id ?? auto
    return (
      <FieldShell label={label} htmlFor={inputId} required={required} hint={hint} error={error} className={containerClassName}>
        <select
          ref={ref}
          id={inputId}
          required={required}
          aria-invalid={error ? true : undefined}
          aria-describedby={describedBy(inputId, hint, error)}
          className={cn(control, 'min-h-touch appearance-none bg-[length:16px] bg-[right_0.75rem_center] bg-no-repeat pr-9', className)}
          style={{
            backgroundImage:
              "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23A3A3A3' stroke-width='2'%3E%3Cpath d='m6 9 6 6 6-6'/%3E%3C/svg%3E\")",
          }}
          {...rest}
        >
          {children}
        </select>
      </FieldShell>
    )
  },
)

interface CheckboxProps extends Omit<InputHTMLAttributes<HTMLInputElement>, 'type'> {
  label: ReactNode
  error?: string
}

export const Checkbox = forwardRef<HTMLInputElement, CheckboxProps>(function Checkbox(
  { label, error, id, className, ...rest }, ref,
) {
  const auto = useId()
  const inputId = id ?? auto
  return (
    <div className={className}>
      <label htmlFor={inputId} className="flex min-h-touch cursor-pointer items-start gap-3 py-2 text-sm text-text">
        <input
          ref={ref}
          id={inputId}
          type="checkbox"
          aria-invalid={error ? true : undefined}
          className="mt-0.5 h-5 w-5 shrink-0 cursor-pointer rounded border-border bg-surface-2 accent-[#D6A83C]"
          {...rest}
        />
        <span>{label}</span>
      </label>
      {error && <p role="alert" className="text-xs text-danger">{error}</p>}
    </div>
  )
})
