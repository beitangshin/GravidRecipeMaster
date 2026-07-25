import { useEffect, useState } from 'react'
import { api } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

const KNOWN_ERRORS: Record<string, string> = {
  '用户名已被使用': 'account.usernameTaken',
  '用户名或密码不正确': 'account.badCredentials',
  '用户名和密码不能为空': 'account.missingFields',
  '用户名长度需在3-32个字符之间': 'account.usernameLength',
  '密码至少需要6个字符': 'account.passwordLength',
}

export default function AccountMenu() {
  const { t } = useLanguage()
  const [username, setUsername] = useState<string | null>(null)
  const [open, setOpen] = useState(false)
  const [mode, setMode] = useState<'login' | 'register'>('login')
  const [form, setForm] = useState({ username: '', password: '' })
  const [error, setError] = useState('')
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    api.me().then((res) => setUsername(res.logged_in ? res.username ?? null : null)).catch(() => {})
  }, [])

  function localValidationError(): string | null {
    const name = form.username.trim()
    if (!name || !form.password) return t('account.missingFields')
    if (mode === 'register') {
      if (name.length < 3 || name.length > 32) return t('account.usernameLength')
      if (form.password.length < 6) return t('account.passwordLength')
    }
    return null
  }

  async function submit() {
    const localError = localValidationError()
    if (localError) {
      setError(localError)
      return
    }
    setError('')
    setSubmitting(true)
    try {
      const result = mode === 'login' ? await api.login(form.username, form.password) : await api.register(form.username, form.password)
      if (!result.ok) {
        const key = result.error ? KNOWN_ERRORS[result.error] : undefined
        setError(key ? t(key) : t('account.genericError'))
        return
      }
      setUsername(result.username ?? form.username)
      setOpen(false)
      setForm({ username: '', password: '' })
    } catch {
      setError(t('account.networkError'))
    } finally {
      setSubmitting(false)
    }
  }

  async function logout() {
    await api.logout().catch(() => {})
    setUsername(null)
  }

  if (username) {
    return (
      <div className="account-menu">
        <span className="account-username">{username}</span>
        <button className="account-btn" onClick={logout}>{t('account.logout')}</button>
      </div>
    )
  }

  return (
    <div className="account-menu">
      <button className="account-btn" onClick={() => setOpen((v) => !v)}>{t('account.loginRegister')}</button>
      {open && (
        <div className="account-popover">
          <div className="account-tabs">
            <button className={mode === 'login' ? 'active' : ''} onClick={() => { setMode('login'); setError('') }}>{t('account.login')}</button>
            <button className={mode === 'register' ? 'active' : ''} onClick={() => { setMode('register'); setError('') }}>{t('account.register')}</button>
          </div>
          <input
            placeholder={t('account.username')}
            value={form.username}
            onChange={(e) => setForm({ ...form, username: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && !submitting && submit()}
          />
          <input
            placeholder={t('account.password')}
            type="password"
            value={form.password}
            onChange={(e) => setForm({ ...form, password: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && !submitting && submit()}
          />
          {error && <div className="account-error">{error}</div>}
          <button className="account-submit" onClick={submit} disabled={submitting}>
            {submitting ? t('account.submitting') : mode === 'login' ? t('account.login') : t('account.register')}
          </button>
        </div>
      )}
    </div>
  )
}
