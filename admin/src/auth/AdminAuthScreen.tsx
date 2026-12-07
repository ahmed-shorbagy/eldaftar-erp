import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import IconButton from '@mui/material/IconButton'
import DarkModeOutlined from '@mui/icons-material/DarkModeOutlined'
import LightModeOutlined from '@mui/icons-material/LightModeOutlined'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useState, type FormEvent } from 'react'
import { BrandMark } from '../theme/BrandMark.tsx'
import type { AdminAccess, AdminAuthGateway } from './AdminAuthGateway.ts'
import { signInFailureCopy } from './signInFailureCopy.ts'
import type { ResolvedTheme } from '../theme/themePreference.ts'

export function AdminAuthScreen({
  status,
  gateway,
  themeMode = 'light',
  onToggleTheme,
}: {
  status: AdminAccess
  gateway: AdminAuthGateway | null
  themeMode?: ResolvedTheme
  onToggleTheme?: () => void
}) {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (busy || gateway === null) return
    setBusy(true)
    setError(null)
    try {
      await gateway.signIn(email, password)
    } catch (failure) {
      setError(signInFailureCopy(failure))
    } finally {
      setBusy(false)
    }
  }

  const message = status === 'checking'
    ? 'جارٍ التحقق من تسجيل الدخول…'
    : status === 'unavailable'
      ? 'خدمة الإدارة غير متاحة الآن. حاول مجددًا.'
      : status === 'denied'
        ? 'هذا الحساب ليس له صلاحية الإدارة. سجّل الدخول بحساب مدير المنصة.'
        : null

  return (
    <Box lang="ar" dir="rtl" sx={{ minHeight: '100vh', bgcolor: 'background.default', color: 'text.primary', display: 'grid', placeItems: 'center', p: 3 }}>
      <Box component="main" sx={{ width: '100%', maxWidth: 440, bgcolor: 'background.paper', border: 1, borderColor: 'divider', borderRadius: 3, p: 3 }}>
        {onToggleTheme && <Box sx={{ display: 'flex', justifyContent: 'flex-end' }}>
          <IconButton aria-label={themeMode === 'dark' ? 'التحويل إلى المظهر الفاتح' : 'التحويل إلى المظهر الداكن'} onClick={onToggleTheme}>
            {themeMode === 'dark' ? <LightModeOutlined /> : <DarkModeOutlined />}
          </IconButton>
        </Box>}
        <Box sx={{ display: 'grid', justifyItems: 'center', gap: 0.5, mb: 3 }}>
          <BrandMark size={88} />
          <Typography component="p" variant="h4" sx={{ fontWeight: 700, lineHeight: 1.2 }}>
            الدفتر
          </Typography>
          <Typography color="text.secondary">دفتر لإدارة محلات الذهب والمجوهرات</Typography>
        </Box>
        <Typography component="h1" variant="h5" sx={{ mb: 1, textAlign: 'center' }}>إدارة الدفتر</Typography>
        <Typography sx={{ mb: 3, textAlign: 'center' }}>سجّل الدخول بالبريد الإلكتروني وكلمة المرور.</Typography>
        <Box component="form" onSubmit={submit} sx={{ display: 'grid', gap: 2 }}>
          <TextField label="البريد الإلكتروني" type="email" autoComplete="username" required value={email} onChange={event => setEmail(event.target.value)} slotProps={{ htmlInput: { dir: 'ltr' } }} />
          <TextField label="كلمة المرور" type="password" autoComplete="current-password" required value={password} onChange={event => setPassword(event.target.value)} />
          {message && (status === 'checking'
            ? <Typography role="status" color="text.secondary">{message}</Typography>
            : <Alert severity={status === 'denied' ? 'warning' : 'error'} role="alert">{message}</Alert>)}
          {error && <Alert severity="error" role="alert">{error}</Alert>}
          <Button type="submit" variant="contained" disabled={busy || gateway === null || status === 'checking'}>
            {busy ? 'جارٍ تسجيل الدخول…' : 'دخول'}
          </Button>
        </Box>
      </Box>
    </Box>
  )
}
