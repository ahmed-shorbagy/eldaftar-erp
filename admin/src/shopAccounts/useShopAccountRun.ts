import { useRef, useState } from 'react'
import type { DialogOutcome } from './PasswordConfirmDialog.tsx'
import {
  ShopAccountError,
  type ShopAccountActionResult,
  type ShopAccountErrorCode,
} from './ShopAccountGateway.ts'
import { shopAccountCopy } from './copy.ts'

/**
 * One deletion or reset sent from the password dialog: one request in flight,
 * a partial run kept open for its retry, and the server's refusal in words.
 */
export function useShopAccountRun({
  onDone,
  onRefused,
  onAccessLost,
}: {
  onDone: (result: ShopAccountActionResult) => void
  /** After a refusal that settles the request (not an unanswered one). */
  onRefused?: (code: ShopAccountErrorCode) => void
  onAccessLost: () => void
}) {
  const [busy, setBusy] = useState(false)
  const [outcome, setOutcome] = useState<DialogOutcome>(null)
  const [partial, setPartial] = useState(false)
  const inFlight = useRef(false)

  const reset = () => {
    setOutcome(null)
    setPartial(false)
  }

  const run = async (send: () => Promise<ShopAccountActionResult>) => {
    if (inFlight.current) return
    inFlight.current = true
    setBusy(true)
    setOutcome(null)
    try {
      const result = await send()
      if (result.status === 'media_pending') {
        setPartial(true)
        setOutcome({ severity: 'warning', text: shopAccountCopy.mediaPending(result.mediaLeft) })
        return
      }
      setPartial(false)
      onDone(result)
    } catch (caught) {
      const code = caught instanceof ShopAccountError ? caught.code : 'unavailable'
      if (code === 'unauthorized') {
        onAccessLost()
        return
      }
      setOutcome({ severity: 'error', text: shopAccountCopy.errors[code] })
      if (code !== 'unavailable' && code !== 'wrong_password' && code !== 'throttled') {
        onRefused?.(code)
      }
    } finally {
      inFlight.current = false
      setBusy(false)
    }
  }

  return { busy, outcome, partial, run, reset }
}
