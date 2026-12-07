import Alert from '@mui/material/Alert'
import Box from '@mui/material/Box'
import Button from '@mui/material/Button'
import Typography from '@mui/material/Typography'
import { useEffect, useRef, useState } from 'react'
import { formatExactCount } from '../subscribers/subscriptionFormat.ts'
import { tokens } from '../theme/tokens.ts'
import {
  countryNameAr,
  PlaceFiguresError,
  type PlaceFigures,
  type PlaceFiguresGateway,
} from './PlaceFiguresGateway.ts'
import { overviewCopy } from './copy.ts'

type Phase = 'loading' | 'ready' | 'error' | 'accessLost'

/**
 * «المتاجر حسب المكان» on the overview (ADR 0060, owner note A2.6): Egypt by
 * governorate, then the other countries, each with its number of shops. It
 * loads on its own, so the other figures stay when it fails.
 */
export function PlaceFiguresSection({
  gateway,
  onAccessLost,
  reloadToken = 0,
}: {
  gateway: PlaceFiguresGateway
  onAccessLost: () => void
  reloadToken?: number
}) {
  const [phase, setPhase] = useState<Phase>('loading')
  const [figures, setFigures] = useState<PlaceFigures | null>(null)
  const [retry, setRetry] = useState(0)
  const requestRef = useRef(0)

  useEffect(() => {
    const requestId = ++requestRef.current
    void gateway.get().then(
      (result) => {
        if (requestId !== requestRef.current) return
        setFigures(result)
        setPhase('ready')
      },
      (error: unknown) => {
        if (requestId !== requestRef.current) return
        if (error instanceof PlaceFiguresError && error.code === 'unauthorized') {
          setPhase('accessLost')
          onAccessLost()
          return
        }
        setPhase('error')
      },
    )
    return () => {
      requestRef.current += 1
    }
  }, [gateway, onAccessLost, reloadToken, retry])

  if (phase === 'accessLost') return null

  return (
    <Box component="section" aria-label={overviewCopy.placesTitle} sx={{ display: 'grid', gap: `${tokens.spaceSm}px`, minWidth: 0 }}>
      <Typography component="h3" variant="h6" sx={{ fontWeight: 700, fontSize: tokens.titleSize, lineHeight: 1.4 }}>
        {overviewCopy.placesTitle}
      </Typography>
      <Typography variant="body2" sx={{ lineHeight: 1.6 }}>{overviewCopy.placesHint}</Typography>
      {phase === 'loading' && figures === null && (
        <Typography role="status">{overviewCopy.placesLoading}</Typography>
      )}
      {phase === 'error' && (
        <Alert
          severity="error"
          action={(
            <Button color="inherit" onClick={() => { setPhase('loading'); setRetry((value) => value + 1) }}>
              {overviewCopy.retry}
            </Button>
          )}
        >
          {overviewCopy.placesError}
        </Alert>
      )}
      {figures && (
        <>
          <Typography sx={{ fontWeight: 600 }}>{overviewCopy.placesTotal(formatExactCount(figures.total))}</Typography>
          <Box sx={{ display: 'grid', gap: `${tokens.spaceMd}px`, gridTemplateColumns: { xs: '1fr', md: '1fr 1fr' } }}>
            <PlaceList
              title={overviewCopy.placesEgyptTitle(formatExactCount(figures.egyptTotal))}
              label={overviewCopy.placesEgypt}
              rows={[
                ...figures.egypt.map((row) => ({ key: row.code, name: row.nameAr, shops: row.shops })),
                ...(figures.egyptUnmatched === '0'
                  ? []
                  : [{ key: 'unmatched', name: overviewCopy.placesUnknown, shops: figures.egyptUnmatched }]),
              ]}
            />
            <PlaceList
              title={overviewCopy.placesOtherCountriesTitle}
              label={overviewCopy.placesOtherCountries}
              rows={[
                ...figures.countries.map((row) => ({
                  key: row.countryCode,
                  name: countryNameAr(row.countryCode),
                  shops: row.shops,
                })),
                ...(figures.countryUnknown === '0'
                  ? []
                  : [{ key: 'unknown', name: overviewCopy.placesUnknown, shops: figures.countryUnknown }]),
              ]}
            />
          </Box>
        </>
      )}
    </Box>
  )
}

function PlaceList({
  title,
  label,
  rows,
}: {
  title: string
  label: string
  rows: Array<{ key: string; name: string; shops: string }>
}) {
  return (
    <Box
      sx={{
        p: `${tokens.spaceMd}px`,
        borderRadius: `${tokens.cardRadius}px`,
        border: 1,
        borderColor: 'divider',
        bgcolor: 'background.paper',
        minWidth: 0,
      }}
    >
      <Typography component="h4" variant="subtitle1" sx={{ fontWeight: 700, mb: 1 }}>{title}</Typography>
      {rows.length === 0 ? (
        <Typography color="text.secondary">{overviewCopy.placesNone}</Typography>
      ) : (
        <Box component="ul" aria-label={label} sx={{ listStyle: 'none', m: 0, p: 0, display: 'grid', gap: 0.5 }}>
          {rows.map((row) => (
            <Box
              component="li"
              key={row.key}
              sx={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'baseline',
                gap: `${tokens.spaceSm}px`,
                py: 0.5,
                borderBottom: 1,
                borderColor: 'divider',
              }}
            >
              <Typography component="span" sx={{ minWidth: 0, overflowWrap: 'anywhere' }}>{row.name}</Typography>
              <Typography
                component="span"
                dir="ltr"
                sx={{ fontWeight: 700, fontVariantNumeric: 'tabular-nums' }}
              >
                {formatExactCount(row.shops)}
              </Typography>
            </Box>
          ))}
        </Box>
      )}
    </Box>
  )
}
