import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Typography from '@mui/material/Typography'
import { useRef, useState } from 'react'
import { createIssueRequestKey } from '../subscribers/subscriptionCodes.ts'
import { tokens } from '../theme/tokens.ts'
import { PasswordConfirmDialog } from './PasswordConfirmDialog.tsx'
import type { ShopAccountGateway, ShopAccountKind } from './ShopAccountGateway.ts'
import { shopAccountCopy } from './copy.ts'
import { useShopAccountRun } from './useShopAccountRun.ts'

/**
 * «مسح الحساب» and «تصفير الحساب» on a shop's page (ADR 0059, owner notes
 * A2.3 and B5). Each asks for the admin's password; the server checks it and
 * runs the action. One request key per action, kept until it is done, so a
 * retry after a lost answer or a partial run is the same request.
 */
export function ShopAccountActions({
  shopId,
  shopName,
  gateway,
  onDeleted,
  onReset,
  onAccessLost,
}: {
  shopId: string
  shopName: string
  gateway: ShopAccountGateway
  /** The shop is gone: close its page and reload the list. */
  onDeleted: (message: string) => void
  onReset: () => void
  onAccessLost: () => void
}) {
  const [kind, setKind] = useState<ShopAccountKind | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const requestKey = useRef<{ kind: ShopAccountKind; key: string } | null>(null)
  const action = useShopAccountRun({
    onDone: (result) => {
      requestKey.current = null
      setKind(null)
      const message = shopAccountCopy.done(result.kind, shopName)
      if (result.kind === 'delete') {
        onDeleted(message)
      } else {
        setNotice(message)
        onReset()
      }
    },
    onRefused: () => {
      requestKey.current = null
    },
    onAccessLost: () => {
      setKind(null)
      onAccessLost()
    },
  })

  const open = (next: ShopAccountKind) => {
    if (requestKey.current?.kind !== next) requestKey.current = null
    action.reset()
    setNotice(null)
    setKind(next)
  }

  const confirm = (password: string) => {
    if (kind === null) return
    requestKey.current ??= { kind, key: createIssueRequestKey() }
    const key = requestKey.current.key
    void action.run(() => gateway.start({ shopId, kind, requestKey: key, password }))
  }

  return (
    <Box
      component="section"
      aria-label={shopAccountCopy.actionsTitle}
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
        {shopAccountCopy.actionsTitle}
      </Typography>
      <Typography color="text.secondary">{shopAccountCopy.actionsIntro}</Typography>
      <Box sx={{ display: 'flex', flexWrap: 'wrap', gap: `${tokens.spaceSm}px` }}>
        <Button variant="outlined" color="error" onClick={() => open('reset')} sx={{ minHeight: 48 }}>
          {shopAccountCopy.kindName('reset')}
        </Button>
        <Button variant="contained" color="error" onClick={() => open('delete')} sx={{ minHeight: 48 }}>
          {shopAccountCopy.kindName('delete')}
        </Button>
      </Box>
      {notice && <Alert severity="success" role="status">{notice}</Alert>}
      <PasswordConfirmDialog
        open={kind !== null}
        title={shopAccountCopy.confirmTitle(kind ?? 'delete', shopName)}
        body={kind === 'reset' ? shopAccountCopy.resetGoes : shopAccountCopy.deleteGoes}
        confirmLabel={shopAccountCopy.confirmButton(kind ?? 'delete')}
        retryLabel={action.partial ? shopAccountCopy.retryMedia : null}
        busy={action.busy}
        outcome={action.outcome}
        onConfirm={confirm}
        onClose={() => {
          const deletedPartly = action.partial && kind === 'delete'
          setKind(null)
          // The rows are gone already; the rest is finished from the request list.
          if (deletedPartly) onDeleted(shopAccountCopy.deletedMediaLeft(shopName))
        }}
      />
    </Box>
  )
}
