import { useEffect, useState } from 'react'
import { api } from '../api'

export default function AccountMenu() {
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
      setError(result.error || '操作失败')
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
        <button className="account-btn" onClick={logout}>退出登录</button>
      </div>
    )
  }

  return (
    <div className="account-menu">
      <button className="account-btn" onClick={() => setOpen((v) => !v)}>登录 / 注册</button>
      {open && (
        <div className="account-popover">
          <div className="account-tabs">
            <button className={mode === 'login' ? 'active' : ''} onClick={() => setMode('login')}>登录</button>
            <button className={mode === 'register' ? 'active' : ''} onClick={() => setMode('register')}>注册</button>
          </div>
          <input
            placeholder="用户名"
            value={form.username}
            onChange={(e) => setForm({ ...form, username: e.target.value })}
          />
          <input
            placeholder="密码"
            type="password"
            value={form.password}
            onChange={(e) => setForm({ ...form, password: e.target.value })}
            onKeyDown={(e) => e.key === 'Enter' && submit()}
          />
          {error && <div className="account-error">{error}</div>}
          <button className="account-submit" onClick={submit}>
            {mode === 'login' ? '登录' : '注册'}
          </button>
        </div>
      )}
    </div>
  )
}
