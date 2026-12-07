import Alert from '@mui/material/Alert'
import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useId, useState } from 'react'
import { tokens } from '../theme/tokens.ts'
import { shopAccountCopy } from './copy.ts'

export type DialogOutcome = { severity: 'error' | 'warning'; text: string } | null

/**
 * The admin's password before a deletion or a reset (ADR 0059 decision 3).
 * The password is sent with the action and checked by the server; the dialog
 * only collects it. It stays open with the answer when the action did not
 * finish, so the same request can be sent again.
 */
export function PasswordConfirmDialog({
  open,
  title,
  body,
  confirmLabel,
  retryLabel,
  busy,
  outcome,
  onConfirm,
  onClose,
}: {
  open: boolean
  title: string
  body: string
  confirmLabel: string
  /** Shown in place of [confirmLabel] after a partial run. */
  retryLabel?: string | null
  busy: boolean
  outcome: DialogOutcome
  onConfirm: (password: string) => void
  onClose: () => void
}) {
  const [password, setPassword] = useState('')
  const titleId = useId()
  const submit = () => {
    if (busy || password.length === 0) return
    onConfirm(password)
  }
  return (
    <Dialog
      open={open}
      onClose={busy ? undefined : onClose}
      aria-labelledby={titleId}
      fullWidth
      maxWidth="sm"
      slotProps={{
        transition: { onExited: () => setPassword('') },
        // Opened over the shop's page: its edge shows on the same dark card.
        paper: { sx: { border: 1, borderColor: 'divider' } },
      }}
    >
      <DialogTitle id={titleId} sx={{ lineHeight: 1.4 }}>{title}</DialogTitle>
      <DialogContent sx={{ display: 'grid', gap: `${tokens.spaceMd}px` }}>
        <Typography>{body}</Typography>
        <form
          onSubmit={(event) => {
            event.preventDefault()
            submit()
          }}
        >
          <TextField
            label={shopAccountCopy.passwordLabel}
            type="password"
            autoComplete="current-password"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            disabled={busy}
            helperText={shopAccountCopy.passwordHelp}
            fullWidth
            autoFocus
            sx={{ mt: 1 }}
          />
        </form>
        {outcome && (
          <Alert severity={outcome.severity} role="alert">{outcome.text}</Alert>
        )}
      </DialogContent>
      <DialogActions sx={{ px: 3, pb: 2, gap: 1, flexWrap: 'wrap' }}>
        <Button variant="outlined" onClick={onClose} disabled={busy} sx={{ minHeight: 48 }}>
          {shopAccountCopy.cancel}
        </Button>
        <Button
          variant="contained"
          color="error"
          onClick={submit}
          disabled={busy || password.length === 0}
          sx={{ minHeight: 48 }}
        >
          {busy ? shopAccountCopy.running : (retryLabel ?? confirmLabel)}
        </Button>
      </DialogActions>
    </Dialog>
  )
}
