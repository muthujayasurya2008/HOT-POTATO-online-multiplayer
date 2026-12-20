import { useEffect, useId, useRef, useState, type FormEvent, type ReactNode } from 'react'

const glyphs = {
  bomb: 'M14.5 6.5 17 4m-2 4 2 2M17 4l2 2m.5-4v1m3 2h-1M18 14a7 7 0 1 1-14 0 7 7 0 0 1 14 0Z',
  plus: 'M12 5v14M5 12h14', arrow: 'M4 12h15m-6-6 6 6-6 6', back: 'M20 12H5m6 6-6-6 6-6', chevron: 'm9 6 6 6-6 6',
  enter: 'M13 5h5a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-5m-9-7h11m-4-4 4 4-4 4',
  settings: 'M10 3h4l.6 2.4 2 .9 2.2-1.2 2.1 2.1-1.2 2.2.9 2L23 12v2l-2.4.6-.9 2 1.2 2.2-2.1 2.1-2.2-1.2-2 .9L14 23h-4l-.6-2.4-2-.9-2.2 1.2-2.1-2.1 1.2-2.2-.9-2L1 14v-2l2.4-.6.9-2-1.2-2.2 2.1-2.1 2.2 1.2 2-.9L10 3Zm5 10a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z',
  user: 'M16 8a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4 21v-2a5 5 0 0 1 5-5h6a5 5 0 0 1 5 5v2',
  people: 'M15 20v-2a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v2m10-12a4 4 0 1 1-8 0 4 4 0 0 1 8 0Zm8 12v-2a4 4 0 0 0-3-4m-2-10a4 4 0 0 1 0 8',
  bluetooth: 'm6 6 12 12-6 4V2l6 4L6 18', eye: 'M2 12s4-6 10-6 10 6 10 6-4 6-10 6-10-6-10-6Zm13 0a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z',
  hidden: 'm3 3 18 18M9 6a11 11 0 0 1 3-.4c6 0 10 6.4 10 6.4a18 18 0 0 1-3 3.2M6 7.5A17 17 0 0 0 2 12s4 6 10 6a11 11 0 0 0 4-.8',
  double: 'M8 7 10 4m7 6 2-4M11 8a6 6 0 1 0 2 8m8-1a5 5 0 1 1-10 0 5 5 0 0 1 10 0Z',
  bolt: 'm13 2-9 12h7l-1 8 10-12h-7l1-8Z', book: 'M12 7v14M3 4h5c2 0 4 1 4 3 0-2 2-3 4-3h5v14h-5c-2 0-4 1-4 3 0-2-2-3-4-3H3V4Z',
  info: 'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0Zm-10-1v6m0-10v.1',
  rules: 'M8 3h8l4 4v14H4V3h4Zm0 6h8m-8 4h8m-8 4h5', copy: 'M8 8h12v13H8zM16 4H4v13', share: 'M12 15V3m-4 4 4-4 4 4M5 12v8h14v-8',
  clock: 'M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0Zm-10-5v5l3 2', check: 'm5 12 4 4L19 6',
  shield: 'm12 2 8 4v5c0 5-4 8-8 11-4-3-8-6-8-11V6l8-4Z', trophy: 'M7 3h10v7a5 5 0 0 1-10 0V3Zm0 2H3v2a4 4 0 0 0 4 4m10-6h4v2a4 4 0 0 1-4 4m-5 4v5m-4 0h8',
} as const
type Glyph = keyof typeof glyphs
function Icon({ name, size = 20 }: { name: Glyph; size?: number }) {
  return <svg aria-hidden="true" width={size} height={size} className="shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round"><path d={glyphs[name]} /></svg>
}

const modes = [
  { id: 'classic', name: 'Classic Bomb', hook: 'One bomb. No secrets.', detail: 'Everyone can see the holder. Whoever has the bomb when time runs out loses.', icon: 'bomb', color: '#ff526d', rgb: '255,48,79' },
  { id: 'double', name: 'Double Bomb', hook: 'Twice the chaos.', detail: 'Two visible bombs, two different holders, and two losers. You can never hold both bombs.', icon: 'double', color: '#ff9b48', rgb: '255,138,36' },
  { id: 'invisible', name: 'Invisible Bomb', hook: 'Trust no one.', detail: 'Only the holder knows. A private 10-second timer attempts a pass to an eligible nearby player and retries if nobody is available.', icon: 'hidden', color: '#c4a8ff', rgb: '163,119,255' },
] as const
type Mode = (typeof modes)[number]
type ModeId = Mode['id']
type Screen = 'splash' | 'login' | 'register' | 'forgot' | 'home' | 'create' | 'created' | 'join' | 'lobby' | 'countdown' | 'game' | 'result' | 'profile' | 'password' | 'settings' | 'connect' | 'help' | 'rules' | 'about' | 'issue'
type Link = 'permission' | 'disabled' | 'denied' | 'scanning' | 'connecting' | 'connected' | 'lost' | 'reconnecting' | 'unavailable' | 'failed'
type Setup = { mode: ModeId; duration: number; privacy: 'Private' | 'Nearby' }
type Player = { id: number; name: string; color: string }
type Room = { code: string; host: number; setup: Setup; players: Player[] }
type Match = { holders: number[]; deadline: number; holdUntil: number; nextPass: number; pending?: { index: number; player: number; at: number }; passed?: { index: number; from: number; to: number; at: number }; secretReceived?: number; retry?: boolean }
const defaultSetup: Setup = { mode: 'classic', duration: 120, privacy: 'Private' }
const peers: Player[] = [{ id: 1, name: 'Nova', color: '#c4a8ff' }, { id: 2, name: 'Pixel', color: '#ff9b48' }, { id: 3, name: 'Jinx', color: '#76e9c1' }]
const durationLabel = (s: number) => s % 60 === 0 ? `${s / 60} min` : `${Math.floor(s / 60)}m ${s % 60}s`
const clock = (s: number) => `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`
const panel = 'rounded-[20px] border border-line bg-surface'
const label = 'text-sm font-bold tracking-[.15em] uppercase'
const field = 'min-h-12 w-full rounded-xl border border-line bg-ink px-4 text-base text-white placeholder:text-muted'
const links: Record<Link, [string, string]> = {
  permission: ['Bluetooth permission', 'Allow nearby-device access to discover players. This preview simulates the Android permission prompt.'],
  disabled: ['Bluetooth is off', 'Enable Bluetooth to begin scanning for nearby players.'],
  denied: ['Permission denied', 'Grant nearby-device permission to connect to a room.'],
  scanning: ['Scanning nearby', 'Looking for available players in range…'],
  connecting: ['Connecting', 'Opening a nearby connection…'],
  connected: ['Connected', 'The simulated nearby connection is ready.'],
  lost: ['Connection lost', 'Transfers are paused until players reconnect.'],
  reconnecting: ['Reconnecting', 'Restoring the nearby connection…'],
  unavailable: ['Player unavailable', 'There are no eligible nearby players right now.'],
  failed: ['Connection failed', 'The connection couldn’t be established. Try scanning again.'],
}
const issues = {
  host: ['Host disconnected', 'The host left before the room could recover. Create a new room or join another game.'],
  closed: ['Room closed', 'This room is no longer accepting players. Ask for a new code.'],
  player: ['Player disconnected', 'A nearby player dropped out. Check the connection before trying again.'],
  cancelled: ['Match cancelled', 'The match ended before a result was recorded.'],
  expired: ['Room code expired', 'This invitation is no longer active. Get a fresh code from the host.'],
  version: ['Unsupported app version', 'For a live match, all players need to use the same version of HOT POTATO.'],
} as const
type Issue = keyof typeof issues

function Button({ children, icon, onClick, variant = 'primary', type = 'button', disabled = false }: { children: ReactNode; icon?: Glyph; onClick?: () => void; variant?: 'primary' | 'secondary' | 'quiet'; type?: 'button' | 'submit'; disabled?: boolean }) {
  return <button type={type} onClick={onClick} disabled={disabled} className={`flex min-h-12 items-center justify-center gap-2 rounded-xl px-5 py-2.5 text-center text-sm font-bold transition enabled:active:scale-[.98] disabled:cursor-not-allowed disabled:opacity-50 ${variant === 'primary' ? 'bg-hot text-ink enabled:hover:bg-[#ff7086]' : variant === 'secondary' ? 'border border-line bg-raised text-white enabled:hover:border-muted' : 'text-muted enabled:hover:bg-raised enabled:hover:text-white'}`}>{icon && <Icon name={icon} />}{children}</button>
}
function IconButton({ icon, name, onClick }: { icon: Glyph; name: string; onClick: () => void }) {
  return <button type="button" aria-label={name} onClick={onClick} className="grid size-11 shrink-0 place-items-center rounded-xl border border-line bg-surface text-muted transition hover:border-muted hover:text-white"><Icon name={icon} /></button>
}
function Status({ ok, children }: { ok: boolean; children: ReactNode }) {
  return <span className={`inline-flex min-w-0 items-center gap-2 text-sm font-medium ${ok ? 'text-mint' : 'text-[#ffae70]'}`}><span className="size-2 shrink-0 rounded-full bg-current shadow-[0_0_10px_currentColor]" />{children}</span>
}
function Brand({ onClick }: { onClick: () => void }) {
  return <button onClick={onClick} className="flex min-h-11 items-center gap-2.5" aria-label="Hot Potato home"><span className="grid size-9 place-items-center rounded-[10px] bg-hot text-ink"><Icon name="bomb" size={23} /></span><span className="font-display text-[28px] leading-none font-extrabold italic tracking-[.025em]">HOT<span className="text-hot"> POTATO</span></span></button>
}
function ModeIcon({ mode }: { mode: Mode }) {
  return <span style={{ color: mode.color, background: `rgba(${mode.rgb},.11)`, borderColor: `rgba(${mode.rgb},.24)` }} className="grid size-11 shrink-0 place-items-center rounded-xl border"><Icon name={mode.icon} size={22} /></span>
}
function Avatar({ player }: { player: Player }) {
  return <span aria-hidden="true" style={{ color: player.color, background: `${player.color}20`, borderColor: `${player.color}50` }} className="grid size-10 shrink-0 place-items-center rounded-xl border font-bold">{[...player.name][0]?.toUpperCase()}</span>
}

function BombArt({ tone = 'red', className = '' }: { tone?: 'red' | 'orange' | 'ghost'; className?: string }) {
  const id = useId().replace(/:/g, '')
  const [light, deep, dark, spark] = tone === 'ghost' ? ['#ba98ff', '#7942de', '#1f123c', '#e9d8ff'] : tone === 'orange' ? ['#ffad54', '#e3510b', '#441708', '#fff1b2'] : ['#ff6172', '#d70e33', '#440b20', '#ffe7a1']
  const fill = (n: string) => `url(#${id}${n})`
  return <svg aria-hidden="true" viewBox="0 0 560 340" className={className} fill="none">
    <defs>
      <radialGradient id={`${id}halo`}><stop stopColor={deep} stopOpacity=".66"/><stop offset=".58" stopColor={deep} stopOpacity=".24"/><stop offset="1" stopColor={deep} stopOpacity="0"/></radialGradient>
      <radialGradient id={`${id}body`} cx=".31" cy=".23" r=".83"><stop stopColor={light}/><stop offset=".37" stopColor={deep}/><stop offset=".8" stopColor={dark}/><stop offset="1" stopColor="#110812"/></radialGradient>
      <linearGradient id={`${id}lock`} x1="0" y1="0" x2="1" y2="1"><stop stopColor="#f6adb7"/><stop offset=".35" stopColor="#703444"/><stop offset=".65" stopColor="#22121c"/><stop offset="1" stopColor="#b85263"/></linearGradient>
      <linearGradient id={`${id}fuse`} x1="0" y1="1" x2="1" y2="0"><stop stopColor="#51202a"/><stop offset=".58" stopColor="#e36845"/><stop offset="1" stopColor={spark}/></linearGradient>
      <pattern id={`${id}mesh`} width="5" height="5" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r=".55" fill="#fff" opacity=".27"/><circle cx="3.5" cy="3.5" r=".45" fill="#0b0009" opacity=".62"/></pattern>
      <filter id={`${id}glow`} x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="8"/></filter>
    </defs>
    <ellipse cx="313" cy="178" rx="239" ry="168" fill={fill('halo')}/>
    <g stroke={light} opacity=".3" transform="rotate(-17 302 190)">
      <ellipse cx="302" cy="190" rx="218" ry="104" strokeDasharray="3 9"/><ellipse cx="302" cy="190" rx="194" ry="88"/><ellipse cx="302" cy="190" rx="169" ry="73" opacity=".65"/><path d="M85 190h434M302 87v206" opacity=".34"/>
    </g>
    <g stroke={light} opacity=".48"><path d="M102 111v18m-9-9h18m347 139v16m-8-8h16M182 71v10m-5-5h10m308 38v12m-6-6h12"/><circle cx="134" cy="234" r="3"/><circle cx="451" cy="194" r="3"/><circle cx="401" cy="286" r="2"/><circle cx="221" cy="294" r="3"/></g>
    <ellipse cx="299" cy="278" rx="105" ry="16" fill={deep} opacity=".46" filter={fill('glow')}/>
    <g transform="rotate(19 295 188)">
      <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke={deep} opacity=".6" strokeWidth="15" filter={fill('glow')}/>
      <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke={fill('fuse')} strokeWidth="10" strokeLinecap="round"/>
      <path d="M294 112c-5-26 37-31 30-60-3-13-14-17-21-17" stroke="#fec387" strokeWidth="2" strokeDasharray="2 6"/>
      <circle cx="295" cy="197" r="94" fill={deep} opacity=".58" filter={fill('glow')}/>
      <circle cx="295" cy="195" r="93" fill={fill('body')} stroke={light} strokeWidth="1.5"/>
      <circle cx="295" cy="195" r="92" fill={fill('mesh')} opacity=".42"/>
      <path d="M219 149c18-27 38-39 66-43m-76 67a86 86 0 0 0 14 69m117 25a85 85 0 0 0 36-44" stroke={light} strokeWidth="2.5" strokeLinecap="round" opacity=".67"/>
      <path d="M226 140c8-10 18-17 31-23" stroke="#fff1e5" strokeWidth="4" opacity=".72" strokeLinecap="round"/>
      <path d="M260 96c0-5 15-10 35-10s35 5 35 10v20c-1 7-15 12-35 12s-35-5-35-12Z" fill={fill('lock')} stroke="#ef8190" strokeWidth="1.3"/>
      <ellipse cx="295" cy="96" rx="34" ry="9" fill={fill('lock')} stroke="#f698a0"/><ellipse cx="295" cy="95" rx="12" ry="3.5" fill="#331321"/>
      <path d="M296 147 263 195h28l-4 42 39-55h-30l9-35Z" fill={light} filter={fill('glow')}/>
      <path d="M296 147 263 195h28l-4 42 39-55h-30l9-35Z" fill="#ffe1d4" stroke="#fff0e4" strokeWidth="1.5" strokeLinejoin="round"/>
      <circle cx="303" cy="35" r="22" fill={spark} opacity=".7" filter={fill('glow')}/>
      <path d="m303 10 4 19 22-6-16 14 13 15-19-8-6 17-3-19-22 3 18-12-12-16 17 10Z" fill={spark}/><circle cx="303" cy="35" r="5" fill="#fff"/>
    </g>
    <g fill={spark}><circle cx="322" cy="31" r="2.4"/><circle cx="401" cy="49" r="2.6"/><circle cx="351" cy="19" r="1.8"/><circle cx="440" cy="90" r="2"/><circle cx="183" cy="134" r="1.7"/><circle cx="473" cy="213" r="1.5"/><path d="m369 33 7-12 2 1-7 12Zm40 37 15-6 1 3-15 5ZM171 194l-13 4-1-2 13-4Zm210 109 9-5 1 2-9 5Z"/></g>
  </svg>
}

function RoomCard({ room, copy, share }: { room: Room; copy: () => void; share: () => void }) {
  const mode = modes.find(m => m.id === room.setup.mode)!
  return <div className={`${panel} grid gap-5 p-5 text-center sm:p-8`}>
    <div><p className={`${label} text-muted`}>Room code</p><p className="mt-1 font-display text-[clamp(3rem,12vw,5rem)] leading-none font-extrabold tracking-[.14em] text-hot">{room.code}</p></div>
    <div className="flex flex-wrap justify-center gap-2"><Button variant="secondary" icon="copy" onClick={copy}>Copy code</Button><Button variant="secondary" icon="share" onClick={share}>Share invite</Button></div>
    <div className="flex flex-wrap justify-center gap-x-4 gap-y-2 border-t border-line pt-4 text-sm text-muted"><span style={{ color: mode.color }}>{mode.name}</span><span>{durationLabel(room.setup.duration)}</span><span>Host: {room.players.find(player => player.id === room.host)?.name}</span><span>{room.setup.privacy}</span></div>
  </div>
}

function PlayerGrid({ players, viewer, host, connected }: { players: Player[]; viewer: number; host: number; connected: boolean }) {
  return <div className="grid gap-2 sm:grid-cols-2">{players.map(p => <div key={p.id} className="flex min-w-0 items-center gap-3 rounded-xl border border-line bg-ink p-3"><Avatar player={p} /><span className="min-w-0 flex-1"><span className="block truncate text-sm font-bold">{p.name}{p.id === viewer ? ' (you)' : ''}</span><span className="block text-sm text-muted">{p.id === host ? 'Host' : 'Player'}</span></span><span aria-label={connected ? 'Connected' : 'Unavailable'} role="img" className={`size-2 shrink-0 rounded-full ${connected ? 'bg-mint' : 'bg-orange'}`} /></div>)}</div>
}

function Password({ value, update, name, autoComplete }: { value: string; update: (v: string) => void; name: string; autoComplete: string }) {
  const [show, setShow] = useState(false)
  return <label className="grid gap-2 text-sm font-bold">{name}<span className="relative block"><input className={`${field} pr-14`} type={show ? 'text' : 'password'} value={value} onChange={e => update(e.target.value)} autoComplete={autoComplete} /><button type="button" aria-label={`${show ? 'Hide' : 'Show'} ${name.toLowerCase()}`} aria-pressed={show} onClick={() => setShow(!show)} className="absolute top-0 right-0 grid size-12 place-items-center rounded-xl text-muted"><Icon name={show ? 'hidden' : 'eye'} /></button></span></label>
}

export default function App() {
  const [screen, setScreen] = useState<Screen>(() => new URLSearchParams(location.search).has('room') ? 'join' : 'home')
  const [profile, setProfile] = useState('')
  const [accounts, setAccounts] = useState<Record<string, { name: string; pass: string }>>({})
  const [setup, setSetup] = useState(defaultSetup)
  const [preset, setPreset] = useState(120)
  const [custom, setCustom] = useState('120')
  const [editing, setEditing] = useState(false)
  const [room, setRoom] = useState<Room | null>(null)
  const [closedCodes, setClosedCodes] = useState<Set<string>>(new Set())
  const [code, setCode] = useState(() => (new URLSearchParams(location.search).get('room') ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6))
  const [joining, setJoining] = useState(false)
  const [link, setLink] = useState<Link>('connected')
  const [connectBack, setConnectBack] = useState<Screen>('home')
  const [issue, setIssue] = useState<Issue>('closed')
  const [issueBack, setIssueBack] = useState<Screen>('home')
  const [userInput, setUserInput] = useState('')
  const [pass, setPass] = useState('')
  const [confirm, setConfirm] = useState('')
  const [currentPass, setCurrentPass] = useState('')
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [prefs, setPrefs] = useState({ sound: true, music: false, animation: true, privacy: true })
  const [statusFrom, setStatusFrom] = useState<Screen>('home')
  const [startsAt, setStartsAt] = useState(0)
  const [now, setNow] = useState(Date.now)
  const [match, setMatch] = useState<Match | null>(null)
  const [viewer, setViewer] = useState(0)
  const [target, setTarget] = useState<number | null>(null)
  const main = useRef<HTMLElement>(null)
  const codeInput = useRef<HTMLInputElement>(null)
  const joinTimer = useRef<number | null>(null)
  const previousView = useRef(screen)
  const go = (page: Screen) => { setError(''); setNotice(''); setScreen(page) }
  const me: Player = { id: 0, name: profile || 'Player One', color: '#ff627a' }
  const mode = modes.find(m => m.id === setup.mode)!
  const liveMode = modes.find(m => m.id === room?.setup.mode) ?? mode
  const connected = link === 'connected'
  const host = room?.host === 0
  const seconds = match ? Math.max(0, Math.ceil((match.deadline - now) / 1000)) : 0
  const holdSeconds = match ? Math.max(0, Math.ceil((match.holdUntil - now) / 1000)) : 0
  const playerName = (id: number) => room?.players.find(p => p.id === id)?.name ?? 'Player'

  useEffect(() => {
    if (previousView.current !== screen) {
      previousView.current = screen
      window.scrollTo(0, 0)
      if (screen === 'join') codeInput.current?.focus()
      else main.current?.focus({ preventScroll: true })
    }
    if (screen !== 'join' && joinTimer.current !== null) {
      window.clearTimeout(joinTimer.current)
      joinTimer.current = null
      setJoining(false)
    }
  }, [screen])
  useEffect(() => {
    if (!notice) return
    const timer = window.setTimeout(() => setNotice(''), 4200)
    return () => window.clearTimeout(timer)
  }, [notice])
  useEffect(() => {
    if (screen !== 'splash') return
    const timer = window.setTimeout(() => setScreen('login'), 1550)
    return () => window.clearTimeout(timer)
  }, [screen])
  useEffect(() => {
    if (screen !== 'connect') return
    const next = { scanning: 'connecting', connecting: 'connected', reconnecting: 'connected' } as const
    if (link !== 'scanning' && link !== 'connecting' && link !== 'reconnecting') return
    const timer = window.setTimeout(() => setLink(next[link]), 850)
    return () => window.clearTimeout(timer)
  }, [screen, link])
  useEffect(() => {
    if (screen !== 'lobby' || !room || room.host === 0 || !connected) return
    const timer = window.setTimeout(() => {
      const t = Date.now()
      setViewer(0); setMatch(null); setNow(t); setStartsAt(t + 3000); setScreen('countdown')
    }, 5000)
    return () => window.clearTimeout(timer)
  }, [screen, room, connected])
  useEffect(() => {
    const active = screen === 'game' || screen === 'countdown' || (screen === 'connect' && connectBack === 'game')
    if (!active || !room) return
    const timer = window.setInterval(() => {
      const t = Date.now()
      setNow(t)
      if (screen === 'countdown' && t >= startsAt + 600) {
        const at = startsAt + 600
        const holders = room.setup.mode === 'double' ? [0, room.players.find(p => p.id !== 0)!.id] : [0]
        setMatch({ holders, deadline: at + room.setup.duration * 1000, holdUntil: at + 10000, nextPass: at + 7000 })
        setScreen('game')
      }
      if (screen !== 'countdown') {
        if (match && t >= match.deadline) { setScreen('result'); return }
        setMatch(m => {
          if (!m || t >= m.deadline) return m
          const eligible = room.players.filter(p => !m.holders.includes(p.id))
          if (room.setup.mode === 'invisible') {
            if (t < m.holdUntil) return m
            if (!connected || !eligible.length) return { ...m, holdUntil: t + 10000, retry: true, secretReceived: undefined }
            const nextPlayer = room.players[(room.players.findIndex(p => p.id === m.holders[0]) + 1) % room.players.length]
            return { ...m, holders: [nextPlayer.id], holdUntil: t + 10000, secretReceived: t, retry: false }
          }
          if (m.pending && t >= m.pending.at) {
            const { index, player } = m.pending
            if (!connected || !eligible.some(p => p.id === player)) return { ...m, pending: undefined, nextPass: t + 5000 }
            return { ...m, holders: m.holders.map((p, i) => i === index ? player : p), pending: undefined, passed: { index, from: m.holders[index], to: player, at: t }, nextPass: t + 6500 }
          }
          const bot = m.holders.findIndex(p => p !== 0)
          if (connected && bot >= 0 && !m.pending && eligible.length && t >= m.nextPass) {
            const candidate = eligible.includes(room.players[0]) ? room.players[0] : eligible[0]
            return { ...m, pending: { index: bot, player: candidate.id, at: t + 380 } }
          }
          return m
        })
      }
    }, 100)
    return () => window.clearInterval(timer)
  }, [screen, room, startsAt, connected, connectBack, match?.deadline])
  useEffect(() => {
    if (screen !== 'game' && screen !== 'countdown' && screen !== 'result') return
    if ((!prefs.music || screen !== 'game') && !prefs.sound) return
    if (typeof AudioContext === 'undefined') return
    const ctx = new AudioContext()
    const tone = (hz: number, volume: number, time: number) => {
      if (ctx.state !== 'running') return
      const osc = ctx.createOscillator(), gain = ctx.createGain()
      osc.type = 'sine'; osc.frequency.value = hz
      gain.gain.setValueAtTime(volume, ctx.currentTime)
      gain.gain.exponentialRampToValueAtTime(.0001, ctx.currentTime + time)
      osc.connect(gain); gain.connect(ctx.destination); osc.start(); osc.stop(ctx.currentTime + time)
    }
    void ctx.resume().then(() => { if (prefs.sound && screen === 'result') tone(196, .09, .45) }).catch(() => {})
    const timer = window.setInterval(() => {
      if (prefs.sound && screen === 'countdown') tone(440, .07, .15)
      if (prefs.music && screen === 'game') tone(98, .055, .4)
    }, screen === 'countdown' ? 1000 : 700)
    return () => { window.clearInterval(timer); void ctx.close().catch(() => {}) }
  }, [screen, prefs.sound, prefs.music])

  function auth(e: FormEvent) {
    e.preventDefault()
    const name = userInput.trim(), key = name.toLowerCase(), account = accounts[key]
    setError('')
    if (screen === 'password') {
      const own = accounts[profile.toLowerCase()]
      if (!own || own.pass !== currentPass) return setError('Current password is incorrect.')
      if (pass.length < 6) return setError('Use at least 6 characters for your new password.')
      if (pass !== confirm) return setError('Passwords do not match.')
      setAccounts({ ...accounts, [profile.toLowerCase()]: { name: profile, pass } }); go('profile'); setNotice('Password updated for this session.'); return
    }
    if (!name) return setError('Enter your username.')
    if (screen === 'forgot') { setNotice('This preview doesn’t send recovery messages. Create a new session account or return to login.'); return }
    if (!pass) return setError('Enter your password.')
    if (screen === 'register') {
      if (account || key === 'player one') return setError('That username is already taken.')
      if (name.length < 3) return setError('Use at least 3 characters for your username.')
      if (pass.length < 6) return setError('Use at least 6 characters for your password.')
      if (pass !== confirm) return setError('Passwords do not match.')
      setAccounts({ ...accounts, [key]: { name, pass } }); setProfile(name); go('home'); return
    }
    if (!account || account.pass !== pass) return setError('Username or password is incorrect.')
    setProfile(account.name); go('home')
  }
  function accountPage(page: Screen) { setUserInput(''); setPass(''); setConfirm(''); setCurrentPass(''); go(page) }
  function openCreate(m?: ModeId) { setEditing(false); setSetup({ ...defaultSetup, mode: m ?? 'classic', privacy: prefs.privacy ? 'Private' : 'Nearby' }); setPreset(120); setCustom('120'); go('create') }
  function editRoom() {
    if (!room) return
    const next = room.setup
    setSetup(next); setPreset([60, 120, 180, 300, 600].includes(next.duration) ? next.duration : 0); setCustom(String(next.duration)); setEditing(true); go('create')
  }
  function createRoom(e: FormEvent) {
    e.preventDefault()
    const duration = preset || Number(custom)
    if (!Number.isInteger(duration) || duration < 15 || duration > 1800) return setError('Choose a duration from 15 to 1,800 seconds.')
    if (!connected) { openConnect('create'); return }
    const configuration = { ...setup, duration }
    setSetup(configuration)
    if (editing && room) { setRoom({ ...room, setup: configuration }); go('lobby'); return }
    const newCode = Array.from({ length: 6 }, () => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[Math.floor(Math.random() * 32)]).join('')
    setRoom({ code: newCode, host: 0, setup: configuration, players: [me] }); go('created')
  }
  function attemptJoin(value: string) {
    if (value.length !== 6 || joinTimer.current !== null) return
    setError(''); setJoining(true)
    joinTimer.current = window.setTimeout(() => {
      joinTimer.current = null; setJoining(false)
      if (!connected || value === 'FA1LED') { setError('Connection failed. Check Bluetooth and try again.'); return }
      if (closedCodes.has(value) || value === 'CLOSED') { setError('Room closed. Ask the host for a new code.'); return }
      if (value === 'INPLAY') { setError('Match already started. Join the next round.'); return }
      if (value === 'EXPIRE') { setError('Room code expired. Ask for another invitation.'); return }
      if (value !== 'POTATO' && value !== room?.code) { setError('Invalid room code. Check the six characters and try again.'); return }
      const joined = room && value === room.code ? room : { code: value, host: 1, setup: defaultSetup, players: [me, ...peers] }
      setRoom(joined); go('lobby')
    }, 800)
  }
  async function copyRoom(share: boolean) {
    if (!room) return
    const url = new URL(location.href); url.searchParams.set('room', room.code)
    try {
      if (share && navigator.share) await navigator.share({ title: 'HOT POTATO', text: `Join HOT POTATO: ${room.code}`, url: url.href })
      else { await navigator.clipboard.writeText(share ? url.href : room.code); setNotice(share ? 'Invitation link copied.' : 'Room code copied.') }
    } catch (err) { if (!(err instanceof DOMException && err.name === 'AbortError')) setNotice(`Share this code manually: ${room.code}`) }
  }
  function begin() {
    if (!room || !connected || room.players.length < (room.setup.mode === 'double' ? 3 : 2)) return
    const t = Date.now(); setViewer(0); setTarget(null); setMatch(null); setNow(t); setStartsAt(t + 3000); go('countdown')
  }
  function openConnect(from: Screen) { setConnectBack(from); go('connect') }
  function showIssue(key: Issue, from: Screen) { setIssue(key); setIssueBack(from); go('issue') }
  function closeRoom() { if (room) setClosedCodes(new Set(closedCodes).add(room.code)); setRoom(null); showIssue('closed', 'home') }
  const utilities: { icon: Glyph; title: string; page: Screen }[] = [{ icon: 'book', title: 'How to Play', page: 'help' }, { icon: 'rules', title: 'Game Rules', page: 'rules' }, { icon: 'settings', title: 'Settings', page: 'settings' }, { icon: 'info', title: 'About the Game', page: 'about' }]
  const title = (eyebrow: string, heading: string, description?: string) => <div><p className={`${label} text-hot`}>{eyebrow}</p><h1 className="mt-1 font-display text-5xl leading-[.96] font-extrabold uppercase italic sm:text-6xl">{heading}</h1>{description && <p className="mt-3 max-w-xl text-base text-muted">{description}</p>}</div>
  let content: ReactNode

  if (screen === 'home') {
    content = <div className="grid gap-5 sm:gap-7">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div><p className={`${label} flex items-center gap-2 text-hot`}><span className="h-0.5 w-5 bg-hot" /> The party starts here</p><h1 className="mt-2 font-display text-[clamp(2.65rem,6.25vw,4.15rem)] leading-[.95] font-extrabold uppercase italic">Hey, <span className="wrap-anywhere">{me.name}.</span></h1></div>
        <div className="flex items-center gap-3"><span className="hidden text-sm text-muted md:block">Your next round starts here.</span>{!profile && <Button variant="secondary" icon="user" onClick={() => accountPage('login')}>Log in</Button>}</div>
      </div>
      <section aria-label="Hot Potato introduction" className="relative isolate min-h-[344px] overflow-hidden rounded-[24px] border border-[#59312e] bg-[#100c10] px-5 py-6 shadow-[0_18px_64px_-32px_#ff463957] sm:min-h-[336px] sm:px-10 sm:py-9">
        <div aria-hidden="true" className="absolute inset-0 -z-20 bg-[radial-gradient(ellipse_at_80%_62%,#70271b_0%,#35111b_35%,#100d13_75%)]" />
        <div aria-hidden="true" className="absolute inset-0 -z-20 bg-[linear-gradient(#ff6f8120_1px,transparent_1px),linear-gradient(90deg,#ff6f8120_1px,transparent_1px)] bg-[size:30px_30px] [mask-image:linear-gradient(90deg,transparent,black)]" />
        <BombArt className="pointer-events-none absolute -right-25 -bottom-5 -z-10 w-[395px] max-w-none sm:-right-9 sm:-bottom-7 sm:w-[560px] lg:right-0 lg:-bottom-8 lg:w-[650px]" />
        <div className="absolute inset-0 -z-10 bg-[linear-gradient(108deg,#100b13_4%,#100b13ca_30%,transparent_75%)] sm:bg-[linear-gradient(90deg,#100b13_0%,transparent_62%)]" aria-hidden="true" />
        <div aria-hidden="true" className="absolute right-4 bottom-3 font-mono text-xs tracking-[.16em] text-[#ffd0ad] sm:right-6 sm:bottom-5">FIG. 01 / LIVE FUSE</div>
        <span className="inline-flex items-center gap-2 rounded-full border border-[#823a48] bg-[#3a1826] px-3 py-1.5 text-xs font-bold tracking-[.14em] text-[#ffb0ba]"><span className="size-1.5 rounded-full bg-hot shadow-[0_0_9px_#ff304f]" /> THE NEARBY PARTY GAME</span>
        <p className="mt-4 font-display text-[clamp(3.7rem,9vw,6.8rem)] leading-[.84] font-extrabold italic tracking-[-.015em]">PASS IT.<br/><span className="bg-gradient-to-r from-[#ff536d] to-[#ffa450] bg-clip-text pr-2 text-transparent">OR BLOW.</span></p>
        <p className="mt-4 max-w-[11rem] text-sm font-medium leading-relaxed text-[#f1dce0] sm:max-w-[20rem] sm:text-base">The fuse is lit. Pass the bomb before time runs out.</p>
      </section>
      <section className="grid gap-3 sm:grid-cols-2 sm:gap-4" aria-label="Play">
        {([{ name: 'Create Room', desc: 'Create a game and invite your friends.', icon: 'plus', primary: true, action: () => openCreate() }, { name: 'Join Room', desc: 'Enter a room code and join your friends.', icon: 'enter', primary: false, action: () => { setCode(''); go('join') } }] as const).map(item => <button key={item.name} onClick={item.action} className={`group flex min-h-[88px] w-full items-center gap-3 rounded-[18px] border px-4 py-3 text-left transition hover:-translate-y-0.5 active:scale-[.99] sm:min-h-[98px] sm:gap-4 sm:px-5 ${item.primary ? 'border-[#ff9879] bg-gradient-to-br from-[#ff5573] to-[#ff994f] text-ink shadow-[0_10px_36px_-12px_#ff553e8a,inset_0_1px_0_#ffffff66]' : 'border-[#584038] bg-gradient-to-br from-[#21191a] to-[#141317] text-white hover:border-[#fd9852]'}`}><span className={`grid size-12 shrink-0 place-items-center rounded-xl border ${item.primary ? 'border-[#19090c38] bg-[#2d0d1220]' : 'border-[#77503c] bg-[#39231c] text-[#ffb481]'}`}><Icon name={item.icon} size={25} /></span><span className="min-w-0 flex-1"><span className="block font-display text-[30px] leading-none font-extrabold uppercase italic">{item.name}</span><span className={`mt-1.5 block text-sm font-medium ${item.primary ? 'text-[#37141c]' : 'text-muted'}`}>{item.desc}</span></span><span className="transition group-hover:translate-x-1"><Icon name="arrow" size={22} /></span></button>)}
      </section>
      <section aria-labelledby="mode-title" className="grid gap-3">
        <div className="flex items-center justify-between gap-2"><h2 id="mode-title" className="flex items-center gap-2 font-display text-[28px] font-extrabold uppercase italic"><span className="text-hot"><Icon name="bolt" size={20} /></span> Game Modes</h2><span className="text-xs font-bold tracking-[.14em] text-muted uppercase">03 ways to play</span></div>
        <div className="grid gap-3 sm:grid-cols-3">{modes.map(m => <button key={m.id} onClick={() => openCreate(m.id)} className={`${panel} flex min-h-[84px] items-center gap-3 p-3 text-left transition hover:border-muted lg:px-4`}><ModeIcon mode={m} /><span className="min-w-0 flex-1"><span className="block font-display text-[23px] leading-none font-bold uppercase italic">{m.name}</span><span className="mt-1.5 block text-sm text-muted">{m.hook}</span></span><span className="hidden text-muted lg:block"><Icon name="chevron" size={16} /></span></button>)}</div>
      </section>
      <nav aria-label="Game resources" className="grid grid-cols-2 gap-2 border-t border-line pt-3 sm:grid-cols-4">{utilities.map(item => <Button key={item.page} variant="quiet" icon={item.icon} onClick={() => { setStatusFrom('home'); go(item.page) }}>{item.title}</Button>)}</nav>
    </div>
  } else if (screen === 'splash') {
    content = <div className="relative flex min-h-[65vh] flex-col items-center justify-center text-center"><BombArt className="w-full max-w-[480px] motion-safe:animate-enter" /><p className="font-display text-7xl leading-none font-extrabold italic">HOT <span className="text-hot">POTATO</span></p><p className={`${label} mt-3 text-muted`}>Pass it before it’s too late!</p><div className="mt-6"><Button onClick={() => accountPage('login')}>Continue</Button></div></div>
  } else if (['login', 'register', 'forgot', 'password'].includes(screen)) {
    const reg = screen === 'register', forgot = screen === 'forgot', change = screen === 'password'
    content = <>{title('Player access', reg ? 'Create account' : forgot ? 'Forgot password?' : change ? 'Change password' : 'Log in', 'Prototype accounts are temporary. Use a made-up password.')}
      <form onSubmit={auth} className={`${panel} grid gap-4 p-5 sm:p-7`}>
        {!change && <label className="grid gap-2 text-sm font-bold">Username<input className={field} autoComplete="username" maxLength={24} value={userInput} onChange={e => setUserInput(e.target.value)} /></label>}
        {change && <Password name="Current password" autoComplete="current-password" value={currentPass} update={setCurrentPass}/>}
        {!forgot && <Password name={change ? 'New password' : 'Password'} autoComplete={reg || change ? 'new-password' : 'current-password'} value={pass} update={setPass}/>}
        {(reg || change) && <Password name="Confirm password" autoComplete="new-password" value={confirm} update={setConfirm}/>}
        {error && <p role="alert" className="text-sm text-[#ff95a5]">{error}</p>}
        <Button type="submit">{reg ? 'Create Account' : forgot ? 'Check recovery options' : change ? 'Save Password' : 'Log in'}</Button>
        {screen === 'login' ? <div className="flex flex-wrap justify-center gap-1"><Button variant="quiet" onClick={() => accountPage('register')}>Create Account</Button><Button variant="quiet" onClick={() => accountPage('forgot')}>Forgot Password</Button><Button variant="quiet" onClick={() => go('home')}>Play as Guest</Button></div> : <Button variant="quiet" onClick={() => change ? go('profile') : accountPage('login')}>{change ? 'Back to Profile' : 'Back to Login'}</Button>}
      </form></>
  } else if (screen === 'create') {
    content = <>{title('01 / Room setup', editing ? 'Game settings' : 'Create room', 'Choose how the round plays, then invite your crew.')}
      <form className="grid gap-6" onSubmit={createRoom}>
        <fieldset className="grid gap-2"><legend className={`${label} mb-2 text-muted`}>Game mode</legend>{modes.map(m => <label key={m.id} className={`${panel} flex cursor-pointer items-center gap-3 p-3.5 transition hover:border-muted has-checked:border-hot has-checked:bg-[#251723]`}><ModeIcon mode={m}/><span className="min-w-0 flex-1"><span className="block font-display text-2xl font-bold uppercase italic">{m.name}</span><span className="block text-sm text-muted">{m.detail}</span></span><input type="radio" name="mode" checked={setup.mode === m.id} onChange={() => setSetup({ ...setup, mode: m.id })} className="size-5 shrink-0 accent-hot" /></label>)}</fieldset>
        <fieldset><legend className={`${label} mb-3 text-muted`}>Game duration</legend><div className="flex flex-wrap gap-2">{[60, 120, 180, 300, 600, 0].map(s => <label key={s} className={`flex min-h-11 cursor-pointer items-center justify-center rounded-xl border px-3 text-sm font-bold has-focus-visible:outline-2 has-focus-visible:outline-offset-2 ${preset === s ? 'border-hot bg-hot text-ink' : 'border-line bg-surface'}`}><input type="radio" name="duration" checked={preset === s} onChange={() => setPreset(s)} className="sr-only"/>{s ? durationLabel(s) : 'Custom'}</label>)}</div>{preset === 0 && <label className="mt-3 grid gap-2 text-sm">Duration in seconds (15–1,800)<input className={field} type="number" min="15" max="1800" step="1" value={custom} onChange={e => setCustom(e.target.value)} /></label>}</fieldset>
        <label className="grid gap-2 text-sm font-bold">Room privacy<select className={field} value={setup.privacy} onChange={e => setSetup({ ...setup, privacy: e.target.value as Setup['privacy'] })}><option>Private</option><option>Nearby</option></select><span className="font-normal text-muted">{setup.privacy === 'Private' ? 'Invite players using the room code.' : 'Mark the room discoverable to nearby players in the native design.'}</span></label>
        <div className={`${panel} p-4 text-sm text-muted`}><strong style={{ color: mode.color }}>{mode.name}</strong> · {durationLabel(preset || Number(custom) || 0)} main timer{mode.id === 'invisible' && ' · separate 10s private holding timer'}</div>
        {error && <p role="alert" className="text-sm text-[#ff95a5]">{error}</p>}
        <Button type="submit" icon={editing ? 'check' : 'plus'}>{editing ? 'Save Settings' : 'Create Room'}</Button>
      </form></>
  } else if (screen === 'created' && room) {
    content = <>{title('02 / Room created', 'Invite your friends!', 'Share the code to bring everyone into the lobby.')}<RoomCard room={room} copy={() => void copyRoom(false)} share={() => void copyRoom(true)}/><p className="flex items-center justify-center gap-2 text-sm text-muted"><span className="size-2 rounded-full bg-hot motion-safe:animate-pulse" /> Waiting for players…</p><Button icon="arrow" onClick={() => go('lobby')}>Open Waiting Lobby</Button></>
  } else if (screen === 'join') {
    content = <>{title('Multiplayer / Join', 'Join room', 'Enter the six-character code shared by your host.')}<form className={`${panel} grid gap-4 p-5 sm:p-7`} onSubmit={e => { e.preventDefault(); if (code.length !== 6) setError('Enter a six-character room code.'); else attemptJoin(code) }}>
      <label className="grid gap-2 text-sm font-bold">Room code<input ref={codeInput} className={`${field} min-h-16 text-center font-mono text-[clamp(1.5rem,6vw,2.5rem)] font-bold tracking-[.2em] uppercase`} placeholder="ABC123" value={code} disabled={joining} autoCapitalize="characters" spellCheck={false} onChange={e => { const v = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6); setCode(v); setError(''); if (v.length === 6) attemptJoin(v) }} /></label>
      {error && <p role="alert" className="text-sm text-[#ff95a5]">{error}</p>}
      <Button type="submit" icon="enter" disabled={joining}>{joining ? 'Connecting…' : 'Join Room'}</Button>
      <Button variant="quiet" disabled={joining} onClick={() => { setCode('POTATO'); attemptJoin('POTATO') }}>Try demo code: POTATO</Button>
      <details className="text-sm text-muted"><summary className="flex min-h-11 cursor-pointer items-center">Preview more join states</summary><p className="pb-2">Try CLOSED, INPLAY, EXPIRE or FA1LED.</p></details>
      </form></>
  } else if (screen === 'lobby' && room) {
    const minimum = room.setup.mode === 'double' ? 3 : 2
    content = <>{title('03 / Waiting lobby', 'Get ready', host ? 'Start the round when everyone is connected.' : 'Waiting for the demo host to start the match…')}<RoomCard room={room} copy={() => void copyRoom(false)} share={() => void copyRoom(true)}/>
      <section className={`${panel} grid gap-4 p-4 sm:p-5`}><div className="flex flex-wrap items-center justify-between gap-2"><h2 className={`${label}`}>{connected ? room.players.length : 1} connected</h2><Status ok={connected}>{connected ? 'Simulated BLE' : links[link][0]}</Status></div><PlayerGrid players={room.players} viewer={0} host={room.host} connected={connected}/>{host && room.players.length < 4 && <Button variant="secondary" icon="people" onClick={() => setRoom({ ...room, players: [me, ...peers] })}>Add demo players</Button>}</section>
      {host ? <><Button icon="bolt" disabled={!connected || room.players.length < minimum} onClick={begin}>Start Game</Button>{room.players.length < minimum && <p className="text-center text-sm text-muted">At least {minimum} players are needed for this mode.</p>}<div className="flex flex-wrap justify-center gap-2"><Button variant="secondary" icon="settings" onClick={editRoom}>Game Settings</Button><Button variant="quiet" onClick={closeRoom}>Close Room</Button></div></> : <Button variant="secondary" onClick={() => go('home')}>Leave Room</Button>}
      <Button variant="quiet" icon="bluetooth" onClick={() => openConnect('lobby')}>Manage Connection</Button></>
  } else if (screen === 'countdown' && room) {
    const count = Math.max(0, Math.ceil((startsAt - now) / 1000))
    content = <div className="relative isolate grid min-h-[62vh] place-content-center overflow-hidden rounded-3xl border border-[#663140] bg-[radial-gradient(ellipse_at_center,#56142a,#14101b_70%)] px-6 text-center"><p className={`${label} text-hot`}>{liveMode.name} / Get ready</p><p key={count} aria-live="assertive" className="font-display text-[clamp(8rem,29vw,15rem)] leading-none font-extrabold italic text-[#ffe5e9] drop-shadow-[0_0_26px_#ff304f] motion-safe:animate-enter">{count || 'GO!'}</p><p className="text-base text-muted">Pass it before it’s too late.</p></div>
  } else if (screen === 'game' && room && match) {
    const secret = liveMode.id === 'invisible'
    const privateView = secret && match.holders[0] === viewer
    const eligible = room.players.filter(p => !match.holders.includes(p.id))
    const publicPass = !secret && match.passed && now - match.passed.at < 1500 ? match.passed : undefined
    const accent = seconds <= 10 ? '#ff657a' : liveMode.color
    const double = liveMode.id === 'double'
    const localBomb = secret ? -1 : match.holders.indexOf(0)
    content = <><div className="flex flex-wrap items-center justify-between gap-2"><div className="flex items-center gap-3"><ModeIcon mode={liveMode}/><div><p className="text-sm font-bold uppercase tracking-wider" style={{ color: liveMode.color }}>Match live</p><h1 className="font-display text-4xl leading-none font-extrabold uppercase italic">{liveMode.name}</h1></div></div><Status ok={connected}>{connected ? 'Simulated BLE' : links[link][0]}</Status></div>
      <div className="grid justify-items-center gap-2 rounded-[20px] border px-4 py-4" style={{ borderColor: `rgba(${liveMode.rgb},.4)`, background: `radial-gradient(ellipse at bottom,rgba(${liveMode.rgb},.15),#101116 73%)` }}><span className={`${label} text-muted`}>Match time remaining</span><p role="timer" className="font-mono text-[clamp(2.75rem,12vw,4.5rem)] leading-none font-bold tracking-tight tabular-nums" style={{ color: accent, textShadow: `0 0 26px ${accent}55` }}>{clock(seconds)}</p><div role="progressbar" aria-label="Main match time remaining" aria-valuemax={room.setup.duration} aria-valuenow={seconds} className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-line"><div className="h-full rounded-full transition-[width] duration-500" style={{ width: `${seconds / room.setup.duration * 100}%`, background: accent }}/></div></div>
      <div className={`grid gap-2.5 ${double ? 'grid-cols-2' : ''}`}>
        {secret ? <div className="relative overflow-hidden rounded-[20px] border border-[#61487e] bg-[radial-gradient(ellipse_at_center_top,#412960,#15101f_72%)] p-4 text-center">
          <p className="inline-flex items-center gap-2 rounded-full border border-[#70538e] bg-[#221830] px-3 py-1.5 text-sm font-bold text-[#e6d4ff]"><Icon name="hidden" size={16}/> Secret ownership</p>
          <BombArt tone="ghost" className="mx-auto -mt-4 w-full max-w-[340px]" />
          {privateView ? <div className="mx-auto grid max-w-sm gap-2 rounded-xl border border-[#76569d] bg-[#20152e] p-3"><p className={`${label} text-[#dfcaff]`}>You have the secret bomb</p><p role="timer" aria-label="Private hold timer" className="font-mono text-4xl font-extrabold tabular-nums text-[#dfcaff]">{clock(holdSeconds)}</p><p role="status" className="text-sm text-muted">{match.retry ? 'No eligible player · retrying at the next interval' : match.secretReceived && now - match.secretReceived < 2300 ? 'Secret bomb received' : 'Private hold timer · auto-pass at zero'}</p></div> : <><p className={`${label} text-[#dfcaff]`}>The bomb is hidden</p><p className="mt-2 text-sm text-muted">Stay nearby. The final holder is revealed when time runs out.</p></>}
        </div> : match.holders.map((holder, index) => {
          const yours = holder === 0, color = index ? '#ff9b48' : '#ff647b'
          const last = publicPass?.index === index ? publicPass : undefined
          const holderPlayer = room.players.find(p => p.id === holder)
          return <div key={index} className="relative min-w-0 overflow-hidden rounded-[20px] border px-2.5 py-4 text-center sm:px-4" style={{ borderColor: yours ? color : `${color}55`, background: `radial-gradient(ellipse at top,${color}2a,#101116 76%)` }}>
            <p className="inline-flex items-center gap-1.5 rounded-full border border-current px-2.5 py-1 text-sm font-bold" style={{ color }}><Icon name="bomb" size={15}/>{double ? (index ? 'Bomb B' : 'Bomb A') : 'Live bomb'}</p>
            <BombArt key={last?.at ?? index} tone={index ? 'orange' : 'red'} className={`mx-auto -mt-3 w-full max-w-[280px] ${last ? 'motion-safe:animate-transfer' : ''}`} />
            <p className="text-sm font-bold uppercase" style={{ color }}>{yours ? 'You have the bomb' : 'Bomb holder'}</p>
            <div className="mt-2 flex flex-wrap items-center justify-center gap-2">{holderPlayer && <Avatar player={holderPlayer}/>}<p className="min-w-0 wrap-anywhere font-display text-3xl leading-none font-extrabold uppercase italic sm:text-4xl">{playerName(holder)}</p></div>
            <p role="status" className="mt-2 min-h-5 wrap-anywhere text-sm text-muted">{last ? `${playerName(last.from)} → ${playerName(last.to)}` : match.pending?.index === index ? 'Confirming transfer…' : ' '}</p>
          </div>
        })}
      </div>
      {localBomb >= 0 && <div className={`${panel} grid gap-2 p-3 sm:grid-cols-2`}>
              <select aria-label="Pass recipient" className={field} value={target !== null && eligible.some(p => p.id === target) ? target : eligible[0]?.id ?? ''} onChange={e => setTarget(Number(e.target.value))} disabled={!connected || !eligible.length}><option value="" disabled>No eligible players</option>{eligible.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}</select>
              <Button icon="arrow" disabled={!connected || !eligible.length || !!match.pending} onClick={() => { const player = eligible.find(p => p.id === target) ?? eligible[0]; if (player) setMatch(m => m && !m.pending ? { ...m, pending: { index: localBomb, player: player.id, at: Date.now() + 380 } } : m) }}>Pass {double ? `Bomb ${localBomb ? 'B' : 'A'}` : 'the Bomb'}</Button>
      </div>}
      <section className={`${panel} grid gap-3 p-4`}><h2 className={`${label} flex items-center gap-2`}><Icon name="people"/>{connected ? room.players.length : 1} players nearby</h2><PlayerGrid players={room.players} viewer={secret ? viewer : 0} host={room.host} connected={connected}/>{secret && <details><summary className="flex min-h-11 items-center text-sm text-muted">Demo: switch phones</summary><label className="grid gap-2 text-sm text-muted">Simulated phone<select className={field} value={viewer} onChange={e => setViewer(Number(e.target.value))}>{room.players.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}</select></label></details>}</section>
      <div className="flex flex-wrap justify-center gap-2"><Button variant="quiet" icon="bluetooth" onClick={() => openConnect('game')}>Connection</Button><Button variant="quiet" onClick={() => { setMatch(null); showIssue('cancelled', 'home') }}>Leave Match</Button></div>
    </>
  } else if (screen === 'result' && room && match) {
    const lost = match.holders.includes(liveMode.id === 'invisible' ? viewer : 0)
    content = <div className="grid gap-5 text-center"><div className={`relative isolate overflow-hidden rounded-3xl border p-6 ${lost ? 'border-[#67303e] bg-[radial-gradient(ellipse_at_top,#581729,#17121d_72%)]' : 'border-[#286753] bg-[radial-gradient(ellipse_at_top,#174f40,#121921_72%)]'}`}>
      <span className={`${label} ${lost ? 'text-hot' : 'text-mint'}`}>Time’s up / {liveMode.name}</span>
      <div className={`mx-auto my-4 grid size-24 place-items-center rounded-full border-[3px] ${lost ? 'border-hot text-hot shadow-[0_0_50px_#ff304f80] motion-safe:animate-burst' : 'border-mint text-mint shadow-[0_0_50px_#25d69560] motion-safe:animate-celebrate'}`}><Icon name={lost ? 'bolt' : 'trophy'} size={48}/></div>
      <h1 className="font-display text-6xl leading-none font-extrabold uppercase italic sm:text-7xl">{lost ? 'You got caught!' : 'You survived!'}</h1>
      <p className="mt-3 text-base text-muted">{durationLabel(room.setup.duration)} match · {room.players.length} players</p>
    </div><div className={`${panel} grid gap-3 p-5 text-left`}><h2 className={`${label} text-muted`}>{liveMode.id === 'invisible' ? 'Secret holder revealed' : 'Final bomb holders'}</h2>{match.holders.map(id => { const p = room.players.find(item => item.id === id); return p && <div key={id} className="flex items-center gap-3"><Avatar player={p}/><span className="min-w-0 flex-1 truncate font-bold">{p.name}</span><span className="text-sm font-bold text-hot">Eliminated</span></div> })}</div>
      <PlayerGrid players={room.players} viewer={liveMode.id === 'invisible' ? viewer : 0} host={room.host} connected={connected}/>
      <Button icon="bolt" onClick={() => { setMatch(null); go('lobby') }}>Play Again</Button><Button variant="secondary" onClick={() => { setMatch(null); go('home') }}>Return Home</Button></div>
  } else if (screen === 'profile') {
    content = <>{title('Player / Account', 'Profile')}<div className={`${panel} flex items-center gap-3 p-5`}><Avatar player={me}/><div className="min-w-0"><p className="truncate font-bold">{me.name}</p><p className="text-sm text-muted">{profile ? 'Session account' : 'Guest player'}</p></div></div>{profile ? <><Button variant="secondary" onClick={() => accountPage('password')}>Change Password</Button><Button variant="secondary" onClick={() => { setProfile(''); accountPage('login') }}>Log Out</Button></> : <Button icon="user" onClick={() => go('splash')}>Log In or Create Account</Button>}<Button variant="quiet" icon="settings" onClick={() => { setStatusFrom('profile'); go('settings') }}>Open Settings</Button></>
  } else if (screen === 'settings') {
    const settings = [{ key: 'sound', name: 'Sound effects', desc: 'Public countdown and match-end cues.' }, { key: 'music', name: 'Music', desc: 'Ambient pulse during the match.' }, { key: 'animation', name: 'Animations', desc: 'Enable transfers, entrances and result effects.' }, { key: 'privacy', name: 'Private rooms by default', desc: 'Use invitation codes for new rooms.' }] as const
    content = <>{title('Control panel', 'Settings', 'Preferences apply to this preview session.')}<div className={`${panel} divide-y divide-line px-4 sm:px-5`}>{settings.map(p => <label key={p.key} className="flex min-h-16 cursor-pointer items-center justify-between gap-3 py-3"><span><span className="block font-bold">{p.name}</span><span className="block text-sm text-muted">{p.desc}</span></span><input type="checkbox" role="switch" checked={prefs[p.key]} onChange={e => setPrefs({ ...prefs, [p.key]: e.target.checked })} className="h-6 w-11 shrink-0 cursor-pointer appearance-none rounded-full border border-muted bg-ink before:ml-1 before:block before:size-4 before:rounded-full before:bg-white checked:border-hot checked:bg-hot checked:before:ml-[22px] checked:before:bg-ink" /></label>)}</div><Button variant="secondary" icon="bluetooth" onClick={() => openConnect('settings')}>Bluetooth & Connections</Button><Button variant="quiet" icon="user" onClick={() => go('profile')}>Player Profile</Button></>
  } else if (screen === 'connect') {
    const [heading, detail] = links[link]
    const busy = link === 'scanning' || link === 'connecting' || link === 'reconnecting'
    content = <>{title('Connection / Nearby', 'Bluetooth')}<div className={`${panel} grid justify-items-center gap-3 p-6 text-center`}><span className={`grid size-16 place-items-center rounded-2xl border border-line bg-ink ${connected ? 'text-mint' : 'text-hot'} ${busy ? 'motion-safe:animate-pulse' : ''}`}><Icon name="bluetooth" size={34}/></span><h2 className="font-display text-4xl font-extrabold uppercase italic">{heading}</h2><p className="text-sm text-muted">{detail}</p><Status ok={connected}>{connected ? 'Simulation active' : 'Not connected'}</Status></div>
      {link === 'permission' ? <div className="grid grid-cols-2 gap-2"><Button onClick={() => setLink('scanning')}>Allow Access</Button><Button variant="secondary" onClick={() => setLink('denied')}>Not Now</Button></div> : <Button icon={connected ? 'check' : 'bluetooth'} disabled={busy} onClick={() => connected ? go(connectBack) : setLink(link === 'lost' || link === 'unavailable' ? 'reconnecting' : link === 'denied' ? 'permission' : 'scanning')}>{connected ? 'Continue' : busy ? heading : link === 'disabled' ? 'Enable Bluetooth' : link === 'lost' || link === 'unavailable' ? 'Reconnect' : 'Try Again'}</Button>}
      <details className={`${panel} px-4 text-sm text-muted`}><summary className="flex min-h-12 cursor-pointer items-center font-bold">Preview connection and exception states</summary><div className="grid gap-2 pb-4 sm:grid-cols-2">{(Object.keys(links) as Link[]).map(key => <Button key={key} variant="secondary" onClick={() => setLink(key)}>{links[key][0]}</Button>)}{(Object.keys(issues) as Issue[]).map(key => <Button key={key} variant="quiet" onClick={() => showIssue(key, 'connect')}>{issues[key][0]}</Button>)}</div></details></>
  } else if (screen === 'issue') {
    content = <>{title('Connection / Attention', issues[issue][0], issues[issue][1])}<div className={`${panel} grid place-items-center p-8 text-hot`}><Icon name="shield" size={58}/></div><Button icon="arrow" onClick={() => go(issueBack)}>{issueBack === 'home' ? 'Return Home' : 'Back to Connection'}</Button><Button variant="secondary" onClick={() => { setCode(''); go('join') }}>Join Another Room</Button></>
  } else {
    const heading = screen === 'help' ? 'How to play' : screen === 'rules' ? 'Game rules' : 'About the game'
    content = <>{title('Hot Potato / Field guide', heading)}
      {screen === 'about' ? <div className={`${panel} grid gap-4 p-5`}><p>HOT POTATO is a nearby party game built around one idea: pass it before it’s too late.</p><p className="text-muted">This interactive web prototype simulates accounts, nearby players and Bluetooth in one browser session. Real Android multiplayer requires a native BLE implementation.</p><Button variant="secondary" onClick={() => go('splash')}>Replay Splash & Account Flow</Button></div> : screen === 'help' ? <div className="grid gap-3">{['Create a room and select your mode and match duration.', 'Invite friends using the room code, or add demo players in the lobby.', 'Pass the bomb when you hold it. Don’t have it when the main timer hits zero.'].map((step, i) => <div key={step} className={`${panel} flex items-center gap-4 p-4`}><span className="font-display text-3xl font-extrabold italic text-hot">0{i + 1}</span><p>{step}</p></div>)}</div> : <div className="grid gap-3">{modes.map(m => <div key={m.id} className={`${panel} flex items-start gap-3 p-4`}><ModeIcon mode={m}/><div><h2 className="font-display text-2xl font-bold uppercase italic">{m.name}</h2><p className="text-sm text-muted">{m.detail}</p></div></div>)}</div>}<Button onClick={() => openCreate()} icon="plus">Create Room</Button></>
  }
  const wide = screen === 'home' || screen === 'splash'
  const back = () => {
    if (screen === 'connect') go(connectBack)
    else if (screen === 'settings') go(statusFrom)
    else if (screen === 'issue') go(issueBack)
    else if (screen === 'create' && editing) go('lobby')
    else if (screen === 'created') go('lobby')
    else if (screen === 'password') go('profile')
    else if (screen === 'register' || screen === 'forgot') accountPage('login')
    else go('home')
  }
  const playing = screen === 'game' || screen === 'countdown' || (screen === 'connect' && connectBack === 'game') || (screen === 'issue' && issueBack === 'connect' && connectBack === 'game')
  return <div data-motion={prefs.animation ? 'on' : 'off'} className="min-h-screen bg-ink text-white">
    <header className="border-b border-line bg-[#0d1018]"><div className="mx-auto flex min-h-[70px] max-w-[1152px] items-center justify-between gap-2 px-4 sm:px-7">
      <Brand onClick={() => { if (playing) { setMatch(null); showIssue('cancelled', 'home') } else go('home') }}/>
      <div className="flex shrink-0 items-center gap-2">
        {!playing && <><button onClick={() => openConnect(screen)} className="mr-2 hidden min-h-11 items-center gap-2 rounded-xl border border-[#284238] bg-[#121e1d] px-3 text-sm font-bold text-mint sm:flex"><Icon name="bluetooth" size={17}/>{connected ? 'BLE Preview' : 'BLE Offline'}</button><IconButton icon="settings" name="Settings" onClick={() => { setStatusFrom(screen === 'settings' ? 'home' : screen); go('settings') }}/><button aria-label="Profile" onClick={() => go('profile')} className="grid size-11 place-items-center rounded-xl border border-[#703447] bg-[#301c29] text-[#ff95a5] transition hover:border-hot"><Icon name="user" size={19}/></button></>}
      </div>
    </div></header>
    <main key={screen} ref={main} tabIndex={-1} className={`mx-auto grid gap-5 px-4 pt-6 pb-8 outline-none motion-safe:animate-route sm:px-7 sm:pt-8 ${wide ? 'max-w-[1152px]' : 'max-w-[688px]'}`}>
      {!wide && screen !== 'countdown' && screen !== 'game' && screen !== 'result' && <div className="justify-self-start"><Button variant="quiet" icon="back" onClick={back}>Back</Button></div>}
      {content}
    </main>
    {notice && <div role="status" className="fixed inset-x-4 bottom-4 z-20 mx-auto max-w-md rounded-xl border border-[#49675c] bg-[#172824] px-4 py-3 text-sm text-white shadow-xl">{notice}</div>}
    {screen === 'home' && <footer className="border-t border-line"><div className="mx-auto flex max-w-[1152px] flex-wrap items-center justify-between gap-2 px-4 py-4 text-sm text-muted sm:px-7"><span>HOT POTATO / Party game prototype</span><span>Local session · Simulated multiplayer</span></div></footer>}
  </div>
}
