import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import ReactMarkdown from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { api, recipeTitle, type Recipe } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'
import { useLanguage } from '../i18n/LanguageContext'

type Message = { role: string; content: string; recipe_ids?: number[] }

export default function Assistant() {
  const [status, setStatus] = useState<{ configured: boolean; database_available: boolean; guideline_library_available: boolean } | null>(null)
  const [messages, setMessages] = useState<Message[]>([])
  const [input, setInput] = useState('')
  const [sending, setSending] = useState(false)
  const [error, setError] = useState('')
  const [recipeCache, setRecipeCache] = useState<Record<number, Recipe>>({})
  const [addingRecipeId, setAddingRecipeId] = useState<number | null>(null)
  const [favoriteIds, setFavoriteIds] = useState<Set<number>>(new Set())
  const bottomRef = useRef<HTMLDivElement>(null)
  const { lang, t } = useLanguage()

  useEffect(() => {
    api.assistantStatus().then(setStatus)
    api.assistantHistory().then((r) => setMessages(r.messages || []))
  }, [])

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  useEffect(() => {
    const ids = new Set<number>()
    messages.forEach((m) => (m.recipe_ids || []).forEach((id) => ids.add(id)))
    ids.forEach((id) => {
      if (!recipeCache[id]) {
        api.recipeDetails(id).then((r) => {
          if (r.ok) setRecipeCache((prev) => ({ ...prev, [id]: r.recipe }))
        })
      }
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [messages])

  async function send() {
    const text = input.trim()
    if (!text || sending) return
    setInput('')
    setError('')
    setSending(true)
    setMessages((prev) => [...prev, { role: 'user', content: text }])
    const result = await api.ask(text)
    if (result.ok) {
      setMessages((prev) => [...prev, { role: 'assistant', content: result.answer || '', recipe_ids: result.recommended_recipe_ids }])
    } else {
      setError(result.error || '未知错误')
    }
    setSending(false)
  }

  async function toggleFavorite(id: number) {
    const result = await api.toggleFavorite(id)
    setFavoriteIds((prev) => {
      const next = new Set(prev)
      if (result.favorite) next.add(id)
      else next.delete(id)
      return next
    })
  }

  async function newConversation() {
    await api.newConversation()
    setMessages([])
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
                  <ReactMarkdown remarkPlugins={[remarkGfm]}>{m.content}</ReactMarkdown>
                </div>
              ) : (
                m.content
              )}
              {m.role === 'assistant' && (m.recipe_ids || []).length > 0 && (
                <div className="recipe-actions">
                  {m.recipe_ids!.map((id) => {
                    const recipe = recipeCache[id]
                    const title = recipe ? recipeTitle(recipe, lang) : `#${id}`
                    return (
                      <span key={id} style={{ display: 'inline-flex', gap: 6, alignItems: 'center', background: '#fff', borderRadius: 10, padding: '4px 8px' }}>
                        <Link to={`/recipes/${id}`}>{t('assistant.viewRecipe', { title })}</Link>
                        <button onClick={() => setAddingRecipeId(id)}>{t('recipes.addToWeek')}</button>
                        <button onClick={() => toggleFavorite(id)}>{favoriteIds.has(id) ? t('fav.saved') : t('fav.save')}</button>
                      </span>
                    )
                  })}
                </div>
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
