import { useEffect, useState } from 'react'
import { api } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

const KNOWN_ERRORS: Record<string, string> = {
  '用户名已被使用': 'account.usernameTaken',
  '用户名或密码不正确': 'account.badCredentials',
  '用户名和密码不能为空': 'account.missingFields',
}

export default function AccountMenu() {
  const { t } = useLanguage()
  const [username, setUsername] = useState<string | null>(null)
  const [open, setOpen] = useState(false)
  const [mode, setMode] = useState<'login' | 'register'>('login')
  const [form, setForm] = useState({ username: '', password: '' })
  const [error, setError] = useState('')

  useEffect(() => {
    api.me().then((res) => setUsername(res.logged_in ? res.username ?? null : null))
  }, [])

  async function submit() {
    setError('')
    const result = mode === 'login' ? await api.login(form.username, form.password) : await api.register(form.username, form.password)
    if (!result.ok) {
      const key = result.error ? KNOWN_ERRORS[result.error] : undefined
      setError(key ? t(key) : t('account.genericError'))
      return
    }
    setUsername(result.username ?? form.username)
    setOpen(false)
    setForm({ username: '', password: '' })
  }

  async function logout() {
    await api.logout()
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
            <button className={mode === 'login' ? 'active' : ''} onClick={() => setMode('login')}>{t('account.login')}</button>
            <button className={mode === 'register' ? 'active' : ''} onClick={() => setMode('register')}>{t('account.register')}</button>
          </div>
          <input
            placeholder={t('account.username')}
            value={form.username}
            onChange={(e) => setForm({ ...form, username: e.target.value })}
          />
          <input
            placeholder={t('account.password')}
            type="password"
            value={form.password}
            onChange={(e) => setForm({ ...form, password: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && submit()}
          />
          {error && <div className="account-error">{error}</div>}
          <button className="account-submit" onClick={submit}>
            {mode === 'login' ? t('account.login') : t('account.register')}
          </button>
        </div>
      )}
    </div>
  )
}
