import type { Config } from 'tailwindcss'

/** Tokens da identidade visual (seção 2). */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        bg: '#080808',
        surface: '#111111',
        'surface-2': '#1A1A1A',
        border: '#262626',
        gold: { DEFAULT: '#D6A83C', light: '#F3CE70' },
        text: '#FFFFFF',
        muted: '#A3A3A3',
        success: { DEFAULT: '#4CAF7A', soft: '#13241B' },
        warning: { DEFAULT: '#D9A441', soft: '#2A2112' },
        danger: { DEFAULT: '#E06C5F', soft: '#2B1513' },
      },
      fontFamily: {
        display: ['"Barlow Condensed"', 'Oswald', 'system-ui', 'sans-serif'],
        sans: ['"Inter Variable"', 'Inter', 'system-ui', '-apple-system', 'Segoe UI', 'Roboto', 'sans-serif'],
      },
      letterSpacing: { display: '0.04em' },
      borderRadius: { card: '14px' },
      transitionDuration: { DEFAULT: '200ms' },
      minHeight: { touch: '44px' },
      minWidth: { touch: '44px' },
      maxWidth: { content: '1200px' },
      boxShadow: { card: '0 1px 0 0 rgba(255,255,255,0.03) inset, 0 8px 24px -12px rgba(0,0,0,0.6)' },
    },
  },
  plugins: [],
} satisfies Config
