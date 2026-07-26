import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import ReactMarkdown, { defaultUrlTransform } from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { api, AuthRequiredError } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'
import { useLanguage } from '../i18n/LanguageContext'

type Message = { role: string; content: string; recipe_ids?: number[] }

// The assistant writes `[操作](recipe:123)` markdown links right after each
// dish it mentions - this renders those as an inline action cluster instead
// of a plain link, so "add to week / favorite / view" sit next to the exact
// dish being discussed rather than in one big list at the end of the reply.
function RecipeActionLink(
  { href, favoriteIds, onToggleFavorite, onAddToWeek, t }: {
    href?: string
    favoriteIds: Set<number>
    onToggleFavorite: (id: number) => void
    onAddToWeek: (id: number) => void
    t: (key: string, vars?: Record<string, string | number>) => string
  },
) {
  const match = href?.match(/^recipe:(\d+)$/)
  if (!match) return null
  const id = Number(match[1])
  return (
    <span className="recipe-inline-actions">
      <Link to={`/recipes/${id}`}>{t('assistant.viewRecipe')}</Link>
      <button onClick={() => onAddToWeek(id)}>{t('recipes.addToWeek')}</button>
      <button onClick={() => onToggleFavorite(id)}>{favoriteIds.has(id) ? t('fav.saved') : t('fav.save')}</button>
    </span>
  )
}

export default function Assistant() {
  const [status, setStatus] = useState<{ configured: boolean; database_available: boolean; guideline_library_available: boolean } | null>(null)
  const [messages, setMessages] = useState<Message[]>([])
  const [input, setInput] = useState('')
  const [sending, setSending] = useState(false)
  const [error, setError] = useState('')
  const [addingRecipeId, setAddingRecipeId] = useState<number | null>(null)
  const [favoriteIds, setFavoriteIds] = useState<Set<number>>(new Set())
  const [needsLogin, setNeedsLogin] = useState(false)
  const bottomRef = useRef<HTMLDivElement>(null)
  const { t } = useLanguage()

  useEffect(() => {
    api.assistantStatus().then(setStatus)
    api.assistantHistory().then((r) => setMessages(r.messages || [])).catch((e) => {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    })
  }, [])

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  async function send() {
    const text = input.trim()
    if (!text || sending) return
    setInput('')
    setError('')
    setSending(true)
    setMessages((prev) => [...prev, { role: 'user', content: text }])
    try {
      const result = await api.ask(text)
      if (result.ok) {
        setMessages((prev) => [...prev, { role: 'assistant', content: result.answer || '', recipe_ids: result.recommended_recipe_ids }])
      } else {
        setError(result.error || '未知错误')
      }
    } catch (e) {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    }
    setSending(false)
  }

  async function toggleFavorite(id: number) {
    try {
      const result = await api.toggleFavorite(id)
      setFavoriteIds((prev) => {
        const next = new Set(prev)
        if (result.favorite) next.add(id)
        else next.delete(id)
        return next
      })
    } catch (e) {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    }
  }

  async function newConversation() {
    try {
      await api.newConversation()
      setMessages([])
    } catch (e) {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    }
  }

  if (needsLogin) {
    return (
      <div>
        <div className="page-header">
          <h1>{t('assistant.title')}</h1>
        </div>
        <div className="panel">
          <p style={{ color: 'var(--muted)' }}>{t('account.loginRequired')}</p>
        </div>
      </div>
    )
  }

  return (
    <div>
      <div className="page-header">
        <span className="badge" style={{ marginBottom: 6, display: 'inline-block' }}>{t('assistant.badge')}</span>
        <h1>{t('assistant.title')}</h1>
        <p>{t('assistant.subtitle')}</p>
      </div>

      <div className="panel">
        <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 12 }}>
          <span className="badge">
            {status?.configured ? t('assistant.configured') : t('assistant.notConfigured')} · {status?.database_available ? t('assistant.dbOk') : t('assistant.dbUnavailable')}
          </span>
          <button onClick={newConversation}>{t('assistant.newConversation')}</button>
        </div>

        <p style={{ fontSize: 12, color: 'var(--muted)', marginTop: 0 }}>
          {t('assistant.disclaimer')}
        </p>

        <div className="chat-transcript">
          {messages.length === 0 && (
            <p style={{ color: 'var(--muted)' }}>
              {t('assistant.emptyHint')}
            </p>
          )}
          {messages.map((m, i) => (
            <div key={i} className={`chat-message ${m.role}`}>
              {m.role === 'assistant' ? (
                <div className="markdown-body">
                  <ReactMarkdown
                    remarkPlugins={[remarkGfm]}
                    urlTransform={(url) => (url.startsWith('recipe:') ? url : defaultUrlTransform(url))}
                    components={{
                      a: ({ href, children }) => {
                        if (href?.startsWith('recipe:')) {
                          return (
                            <RecipeActionLink
                              href={href}
                              favoriteIds={favoriteIds}
                              onToggleFavorite={toggleFavorite}
                              onAddToWeek={setAddingRecipeId}
                              t={t}
                            />
                          )
                        }
                        return <a href={href}>{children}</a>
                      },
                    }}
                  >
                    {m.content}
                  </ReactMarkdown>
                </div>
              ) : (
                m.content
              )}
            </div>
          ))}
          {error && <div className="chat-message assistant" style={{ background: '#fbe3de', color: '#9b4632' }}>{t('assistant.error', { msg: error })}</div>}
          <div ref={bottomRef} />
        </div>

        <div className="search-row">
          <input
            placeholder={t('assistant.placeholder')}
            value={input}
            onChange={(e) => setInput(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && send()}
            disabled={sending}
          />
          <button className="primary" onClick={send} disabled={sending || !status?.configured}>
            {sending ? t('assistant.sending') : t('assistant.send')}
          </button>
        </div>
      </div>

      {addingRecipeId !== null && (
        <AddToPlanModal recipeId={addingRecipeId} onClose={() => setAddingRecipeId(null)} />
      )}
    </div>
  )
}
