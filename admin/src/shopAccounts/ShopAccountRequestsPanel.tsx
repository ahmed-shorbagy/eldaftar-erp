import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Dialog from '@mui/material/Dialog'
import DialogActions from '@mui/material/DialogActions'
import DialogContent from '@mui/material/DialogContent'
import DialogTitle from '@mui/material/DialogTitle'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useCallback, useEffect, useRef, useState } from 'react'
import { formatServerInstant } from '../subscribers/subscriptionFormat.ts'
import { tokens } from '../theme/tokens.ts'
import { PasswordConfirmDialog } from './PasswordConfirmDialog.tsx'
import {
  ShopAccountError,
  type OpenShopAccountRequest,
  type ShopAccountGateway,
} from './ShopAccountGateway.ts'
import { shopAccountCopy } from './copy.ts'
import { useShopAccountRun } from './useShopAccountRun.ts'

type ListState =
  | { phase: 'loading' }
  | { phase: 'error' }
  | { phase: 'ready'; rows: OpenShopAccountRequest[] }

/**
 * The owners' open requests to delete or reset their account (ADR 0059,
 * owner note A2.2): «موافقة» with the admin's password runs it on the
 * server; «رفض» records a reason the owner sees in the app.
 */
export function ShopAccountRequestsPanel({
  gateway,
  onAccessLost,
  onChanged,
  timeZone,
}: {
  gateway: ShopAccountGateway
  onAccessLost: () => void
  /** A shop was deleted or reset: the directory reloads. */
  onChanged?: () => void
  timeZone?: string
}) {
  const [list, setList] = useState<ListState>({ phase: 'loading' })
  const [reload, setReload] = useState(0)
  const [notice, setNotice] = useState<string | null>(null)
  const [approving, setApproving] = useState<OpenShopAccountRequest | null>(null)
  const [rejecting, setRejecting] = useState<OpenShopAccountRequest | null>(null)
  const loadRef = useRef(0)

  useEffect(() => {
    const id = ++loadRef.current
    let alive = true
    gateway.listOpen().then(
      (answer) => {
        if (alive && id === loadRef.current) setList({ phase: 'ready', rows: answer.rows })
      },
      (caught: unknown) => {
        if (!alive || id !== loadRef.current) return
        if (caught instanceof ShopAccountError && caught.code === 'unauthorized') {
          onAccessLost()
          return
        }
        setList({ phase: 'error' })
      },
    )
    return () => {
      alive = false
    }
  }, [gateway, onAccessLost, reload])

  const refresh = useCallback(() => {
    setList({ phase: 'loading' })
    setReload((value) => value + 1)
  }, [])

  const approval = useShopAccountRun({
    onDone: (result) => {
      setNotice(shopAccountCopy.done(result.kind, approving?.shopName ?? ''))
      setApproving(null)
      refresh()
      onChanged?.()
    },
    onRefused: (code) => {
      if (code === 'not_found' || code === 'decided') refresh()
    },
    onAccessLost: () => {
      setApproving(null)
      onAccessLost()
    },
  })

  return (
    <Box
      component="section"
      aria-label={shopAccountCopy.requestsTitle}
      sx={{
        p: 2,
        mb: 2,
        borderRadius: '16px',
        border: 1,
        borderColor: 'divider',
        bgcolor: 'background.paper',
        display: 'grid',
        gap: `${tokens.spaceMd}px`,
      }}
    >
      <Typography component="h2" variant="h6" sx={{ fontWeight: 700 }}>
        {shopAccountCopy.requestsTitle}
      </Typography>
      <Typography color="text.secondary">{shopAccountCopy.requestsIntro}</Typography>
      {notice && <Alert severity="success" role="status" onClose={() => setNotice(null)}>{notice}</Alert>}
      {list.phase === 'loading' && <Typography role="status">{shopAccountCopy.requestsLoading}</Typography>}
      {list.phase === 'error' && (
        <Alert
          severity="error"
          action={<Button color="inherit" onClick={refresh}>{shopAccountCopy.retry}</Button>}
        >
          {shopAccountCopy.requestsError}
        </Alert>
      )}
      {list.phase === 'ready' && list.rows.length === 0 && (
        <Typography>{shopAccountCopy.requestsEmpty}</Typography>
      )}
      {list.phase === 'ready' && list.rows.length > 0 && (
        <Box component="ul" sx={{ listStyle: 'none', m: 0, p: 0, display: 'grid', gap: `${tokens.spaceSm}px` }}>
          {list.rows.map((row) => (
            <Box
              component="li"
              key={row.id}
              aria-label={`${shopAccountCopy.kindName(row.kind)} · ${row.shopName}`}
              sx={{
                p: 2,
                borderRadius: '12px',
                border: 1,
                borderColor: 'divider',
                display: 'flex',
                flexWrap: 'wrap',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: `${tokens.spaceSm}px`,
              }}
            >
              <Box sx={{ display: 'grid', gap: 0.5, minWidth: 0 }}>
                <Typography sx={{ fontWeight: 700, overflowWrap: 'anywhere' }}>{row.shopName}</Typography>
                <Typography color={row.kind === 'delete' ? 'error' : 'text.primary'}>
                  {shopAccountCopy.kindName(row.kind)}
                  {row.origin === 'admin' ? ` · ${shopAccountCopy.originAdmin}` : ''}
                </Typography>
                <Typography variant="body2" color="text.secondary">
                  {shopAccountCopy.columnRequestedAt}: {formatServerInstant(row.requestedAt, timeZone)}
                </Typography>
                <Typography variant="body2" color="text.secondary">
                  {shopAccountCopy.columnStatus}:{' '}
                  {row.status === 'pending' ? shopAccountCopy.statusPending : shopAccountCopy.statusExecuting}
                </Typography>
              </Box>
              <Box sx={{ display: 'flex', flexWrap: 'wrap', gap: `${tokens.spaceSm}px` }}>
                {row.status === 'pending' && (
                  <Button variant="outlined" onClick={() => setRejecting(row)} sx={{ minHeight: 48 }}>
                    {shopAccountCopy.reject}
                  </Button>
                )}
                <Button
                  variant="contained"
                  color="error"
                  onClick={() => {
                    approval.reset()
                    setNotice(null)
                    setApproving(row)
                  }}
                  sx={{ minHeight: 48 }}
                >
                  {row.status === 'pending' ? shopAccountCopy.approve : shopAccountCopy.finish}
                </Button>
              </Box>
            </Box>
          ))}
        </Box>
      )}
      <PasswordConfirmDialog
        open={approving !== null}
        title={shopAccountCopy.confirmTitle(approving?.kind ?? 'delete', approving?.shopName ?? '')}
        body={approving?.kind === 'reset' ? shopAccountCopy.resetGoes : shopAccountCopy.deleteGoes}
        confirmLabel={shopAccountCopy.confirmButton(approving?.kind ?? 'delete')}
        retryLabel={approval.partial ? shopAccountCopy.retryMedia : null}
        busy={approval.busy}
        outcome={approval.outcome}
        onConfirm={(password) => {
          const target = approving
          if (target === null) return
          void approval.run(() => gateway.approve(target.id, password))
        }}
        onClose={() => {
          const partly = approval.partial
          setApproving(null)
          if (partly) {
            refresh()
            onChanged?.()
          }
        }}
      />
      <RejectDialog
        request={rejecting}
        gateway={gateway}
        onClose={() => setRejecting(null)}
        onRejected={() => {
          setRejecting(null)
          setNotice(shopAccountCopy.rejected)
          refresh()
        }}
        onSettled={refresh}
        onAccessLost={() => {
          setRejecting(null)
          onAccessLost()
        }}
      />
    </Box>
  )
}

function RejectDialog({
  request,
  gateway,
  onClose,
  onRejected,
  onSettled,
  onAccessLost,
}: {
  request: OpenShopAccountRequest | null
  gateway: ShopAccountGateway
  onClose: () => void
  onRejected: () => void
  /** The request was answered or removed meanwhile. */
  onSettled: () => void
  onAccessLost: () => void
}) {
  const [reason, setReason] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const inFlight = useRef(false)

  const send = async () => {
    if (request === null || inFlight.current) return
    const trimmed = reason.trim()
    if (trimmed.length < 3 || trimmed.length > 300) {
      setError(shopAccountCopy.errors.invalid_reason)
      return
    }
    inFlight.current = true
    setBusy(true)
    setError(null)
    try {
      // The server answers a repeat of the same reason with the first rejection.
      await gateway.reject(request.id, trimmed)
      onRejected()
    } catch (caught) {
      const code = caught instanceof ShopAccountError ? caught.code : 'unavailable'
      if (code === 'unauthorized') {
        onAccessLost()
        return
      }
      setError(shopAccountCopy.errors[code])
      if (code === 'not_found' || code === 'decided') onSettled()
    } finally {
      inFlight.current = false
      setBusy(false)
    }
  }

  return (
    <Dialog
      open={request !== null}
      onClose={busy ? undefined : onClose}
      fullWidth
      maxWidth="sm"
      aria-labelledby="shop-account-reject-title"
      slotProps={{
        transition: {
          onExited: () => {
            setReason('')
            setError(null)
          },
        },
        paper: { sx: { border: 1, borderColor: 'divider' } },
      }}
    >
      <DialogTitle id="shop-account-reject-title" sx={{ lineHeight: 1.4 }}>
        {shopAccountCopy.rejectTitle}
        {request ? ` · ${shopAccountCopy.kindName(request.kind)} «${request.shopName}»` : ''}
      </DialogTitle>
      <DialogContent sx={{ display: 'grid', gap: `${tokens.spaceMd}px` }}>
        <Typography>{shopAccountCopy.rejectIntro}</Typography>
        <TextField
          label={shopAccountCopy.rejectReason}
          value={reason}
          onChange={(event) => setReason(event.target.value)}
          disabled={busy}
          helperText={shopAccountCopy.rejectReasonHelp}
          multiline
          minRows={2}
          slotProps={{ htmlInput: { maxLength: 300 } }}
          sx={{ mt: 1 }}
        />
        {error && <Alert severity="error" role="alert">{error}</Alert>}
      </DialogContent>
      <DialogActions sx={{ px: 3, pb: 2, gap: 1, flexWrap: 'wrap' }}>
        <Button variant="outlined" onClick={onClose} disabled={busy} sx={{ minHeight: 48 }}>
          {shopAccountCopy.cancel}
        </Button>
        <Button variant="contained" onClick={() => void send()} disabled={busy} sx={{ minHeight: 48 }}>
          {busy ? shopAccountCopy.rejecting : shopAccountCopy.rejectSend}
        </Button>
      </DialogActions>
    </Dialog>
  )
}
