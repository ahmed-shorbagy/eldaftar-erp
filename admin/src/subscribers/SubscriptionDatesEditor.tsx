import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import TextField from '@mui/material/TextField'
import Typography from '@mui/material/Typography'
import { useRef, useState } from 'react'
import { tokens } from '../theme/tokens.ts'
import { createIssueRequestKey } from './subscriptionCodes.ts'
import {
  fromLocalDate,
  SubscriptionDatesError,
  toLocalDate,
  type SubscriptionDatesGateway,
} from './SubscriptionDatesGateway.ts'
import { subscriberCopy } from './copy.ts'

type Outcome = { severity: 'success' | 'error'; text: string } | null

/**
 * «تعديل تاريخ البدء وتاريخ الانتهاء» on a shop's page (ADR 0060, owner note
 * A2.4). One request per change: the button waits for the answer, and a retry
 * after a failure sends the same request key, so the change is made once.
 */
export function SubscriptionDatesEditor({
  shopId,
  startsAt,
  expiresAt,
  gateway,
  onChanged,
  onAccessLost,
}: {
  shopId: string
  startsAt: string | null
  expiresAt: string | null
  gateway: SubscriptionDatesGateway
  onChanged: () => void
  onAccessLost: () => void
}) {
  const [open, setOpen] = useState(false)
  const [start, setStart] = useState(() => toLocalDate(startsAt))
  const [end, setEnd] = useState(() => toLocalDate(expiresAt))
  const [reason, setReason] = useState('')
  const [busy, setBusy] = useState(false)
  const [outcome, setOutcome] = useState<Outcome>(null)
  const [fieldError, setFieldError] = useState<string | null>(null)
  // The key of the last attempt that got no answer, with what it sent.
  const pending = useRef<{ key: string; body: string } | null>(null)

  const begin = () => {
    setStart(toLocalDate(startsAt))
    setEnd(toLocalDate(expiresAt))
    setReason('')
    setFieldError(null)
    setOutcome(null)
    pending.current = null
    setOpen(true)
  }

  const save = async () => {
    if (busy) return
    setOutcome(null)
    const startIso = fromLocalDate(start, startsAt)
    const endIso = fromLocalDate(end, expiresAt)
    if (startIso === null || endIso === null) {
      setFieldError(subscriberCopy.datesMissing)
      return
    }
    if (Date.parse(endIso) <= Date.parse(startIso)) {
      setFieldError(subscriberCopy.datesOrderError)
      return
    }
    const trimmed = reason.trim()
    if (trimmed.length < 3 || trimmed.length > 300) {
      setFieldError(subscriberCopy.datesReasonError)
      return
    }
    setFieldError(null)
    const body = JSON.stringify([shopId, startIso, endIso, trimmed])
    if (pending.current === null || pending.current.body !== body) {
      pending.current = { key: createIssueRequestKey(), body }
    }
    setBusy(true)
    try {
      await gateway.setDates({
        shopId,
        startsAt: startIso,
        expiresAt: endIso,
        reason: trimmed,
        requestKey: pending.current.key,
      })
      pending.current = null
      setOpen(false)
      setOutcome({ severity: 'success', text: subscriberCopy.datesDone })
      onChanged()
    } catch (caught) {
      const code = caught instanceof SubscriptionDatesError ? caught.code : 'unavailable'
      if (code === 'unauthorized') {
        onAccessLost()
        return
      }
      // A refusal settles the request; only an unanswered one keeps its key.
      if (code !== 'unavailable') pending.current = null
      const text = {
        invalid_dates: subscriberCopy.datesOrderError,
        invalid_reason: subscriberCopy.datesReasonError,
        not_found: subscriberCopy.datesNotFound,
        conflict: subscriberCopy.datesConflict,
        unavailable: subscriberCopy.datesUnavailable,
      }[code]
      setOutcome({ severity: 'error', text })
    } finally {
      setBusy(false)
    }
  }

  return (
    <Box
      component="section"
      aria-label={subscriberCopy.datesSection}
      sx={{
        p: 2,
        borderRadius: '16px',
        border: 1,
        borderColor: 'divider',
        bgcolor: 'background.paper',
        display: 'grid',
        gap: `${tokens.spaceMd}px`,
      }}
    >
      <Typography component="h3" variant="subtitle1" sx={{ fontWeight: 700 }}>
        {subscriberCopy.datesSection}
      </Typography>
      {!open ? (
        <Button variant="outlined" onClick={begin} sx={{ minHeight: 48, justifySelf: 'start' }}>
          {subscriberCopy.datesEdit}
        </Button>
      ) : (
        <>
          <Typography color="text.secondary">{subscriberCopy.datesIntro}</Typography>
          <Box sx={{ display: 'grid', gap: `${tokens.spaceMd}px`, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
            <TextField
              type="date"
              label={subscriberCopy.datesStart}
              value={start}
              onChange={(event) => setStart(event.target.value)}
              disabled={busy}
              slotProps={{ inputLabel: { shrink: true }, htmlInput: { dir: 'ltr' } }}
            />
            <TextField
              type="date"
              label={subscriberCopy.datesEnd}
              value={end}
              onChange={(event) => setEnd(event.target.value)}
              disabled={busy}
              slotProps={{ inputLabel: { shrink: true }, htmlInput: { dir: 'ltr' } }}
            />
          </Box>
          <TextField
            label={subscriberCopy.datesReason}
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            disabled={busy}
            helperText={subscriberCopy.datesReasonHelp}
            slotProps={{ htmlInput: { maxLength: 300 } }}
          />
          {fieldError && <Alert severity="error">{fieldError}</Alert>}
          <Box sx={{ display: 'flex', flexWrap: 'wrap', gap: `${tokens.spaceSm}px` }}>
            <Button variant="contained" disabled={busy} onClick={() => void save()} sx={{ minHeight: 48 }}>
              {busy ? subscriberCopy.datesSaving : subscriberCopy.datesSave}
            </Button>
            <Button variant="text" disabled={busy} onClick={() => setOpen(false)} sx={{ minHeight: 48 }}>
              {subscriberCopy.datesCancel}
            </Button>
          </Box>
        </>
      )}
      {outcome && (
        <Alert severity={outcome.severity} role={outcome.severity === 'success' ? 'status' : 'alert'}>
          {outcome.text}
        </Alert>
      )}
    </Box>
  )
}
