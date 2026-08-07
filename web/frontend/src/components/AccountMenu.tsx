import { useEffect, useState } from 'react'
import { api } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

const KNOWN_ERRORS: Record<string, string> = {
  '用户名或密码不正确': 'account.badCredentials',
  '用户名和密码不能为空': 'account.missingFields',
  '请求过于频繁，请稍后再试': 'account.rateLimited',
}

export default function AccountMenu() {
  const { t } = useLanguage()
  const [username, setUsername] = useState<string | null>(null)
  const [open, setOpen] = useState(false)
  const [form, setForm] = useState({ username: '', password: '' })
  const [error, setError] = useState('')
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    api.me().then((res) => setUsername(res.logged_in ? res.username ?? null : null)).catch(() => {})
  }, [])

  async function submit() {
    if (!form.username.trim() || !form.password) {
      setError(t('account.missingFields'))
      return
    }
    setError('')
    setSubmitting(true)
    try {
      const result = await api.login(form.username, form.password)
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
      <button className="account-btn" onClick={() => setOpen((v) => !v)}>{t('account.login')}</button>
      {open && (
        <div className="account-popover">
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
            {submitting ? t('account.submitting') : t('account.login')}
          </button>
        </div>
      )}
    </div>
  )
}
