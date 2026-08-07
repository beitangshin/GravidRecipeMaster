import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import ReactMarkdown, { defaultUrlTransform } from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { api, AuthRequiredError } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'
import { useLanguage } from '../i18n/LanguageContext'

type Message = { role: string; content: string; recipe_ids?: number[] }

type ThinkingStep =
  | { type: 'progress'; round: number; total: number }
  | { type: 'thinking'; content: string }
  | { type: 'tool_call'; tool: string; args: Record<string, unknown> }
  | { type: 'tool_result'; tool: string; summary: string }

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

/** Emoji icon + label for each tool type. */
function toolLabel(tool: string): { icon: string; label: string } {
  switch (tool) {
    case 'search_recipes':
      return { icon: '🔍', label: '搜索菜谱' }
    case 'get_recipe_details':
      return { icon: '📖', label: '读取菜谱详情' }
    case 'search_ingredients':
      return { icon: '🥘', label: '搜索配料' }
    case 'search_local_guides':
      return { icon: '📚', label: '搜索指南' }
    case 'read_local_guide':
      return { icon: '📄', label: '读取指南' }
    case 'web_search':
      return { icon: '🌐', label: '联网搜索' }
    case 'read_web_page':
      return { icon: '🔗', label: '读取网页' }
    case 'save_weekly_menu':
      return { icon: '📅', label: '保存菜单' }
    case 'remember_preference':
      return { icon: '💾', label: '记住偏好' }
    case 'forget_preference':
      return { icon: '🗑️', label: '遗忘偏好' }
    default:
      return { icon: '⚙️', label: tool }
  }
}

/** Format tool arguments for human-readable display. */
function formatArgs(tool: string, args: Record<string, unknown>): string {
  if (tool === 'search_recipes' && typeof args.query === 'string') return args.query
  if (tool === 'get_recipe_details' && typeof args.recipe_id === 'number') return `#${args.recipe_id}`
  if (tool === 'search_local_guides' && typeof args.query === 'string') return args.query
  if (tool === 'read_local_guide' && typeof args.chunk_id === 'number') return `片段 #${args.chunk_id}`
  if (tool === 'search_ingredients' && typeof args.query === 'string') return args.query
  if (tool === 'web_search' && typeof args.query === 'string') return args.query
  if (tool === 'read_web_page' && typeof args.url === 'string') return (args.url as string).substring(0, 60)
  return Object.values(args).filter(v => typeof v === 'string' || typeof v === 'number').join(', ')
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
  const [thinkingSteps, setThinkingSteps] = useState<ThinkingStep[]>([])
  const [showThinking, setShowThinking] = useState(true)
  const bottomRef = useRef<HTMLDivElement>(null)
  const stepsEndRef = useRef<HTMLDivElement>(null)
  const { t } = useLanguage()

  useEffect(() => {
    api.assistantStatus().then(setStatus)
    api.assistantHistory().then((r) => setMessages(r.messages || [])).catch((e) => {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    })
  }, [])

  // Auto-scroll thinking steps and chat
  useEffect(() => {
    stepsEndRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [thinkingSteps])

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  const send = useCallback(async () => {
    const text = input.trim()
    if (!text || sending) return
    setInput('')
    setError('')
    setSending(true)
    setThinkingSteps([])
    setShowThinking(true)
    setMessages((prev) => [...prev, { role: 'user', content: text }])

    try {
      await api.askStreaming(text, (event) => {
        const type = event.type as string
        if (type === 'answer') {
          setMessages((prev) => [
            ...prev,
            { role: 'assistant', content: (event.content as string) || '', recipe_ids: (event.recommended_recipe_ids as number[]) || [] },
          ])
          setSending(false)
        } else if (type === 'error') {
          setError((event.content as string) || '未知错误')
          setSending(false)
        } else if (type === 'thinking') {
          setThinkingSteps((prev) => [...prev, event as ThinkingStep])
        } else {
          // progress / tool_call / tool_result
          setThinkingSteps((prev) => [...prev, event as ThinkingStep])
        }
      })
    } catch (e) {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else {
        setError(String(e))
      }
    } finally {
      setSending(false)
    }
  }, [input, sending])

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
      setThinkingSteps([])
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
          {messages.length === 0 && !sending && (
            <p style={{ color: 'var(--muted)' }}>
              {t('assistant.emptyHint')}
            </p>
          )}

          {/* Messages */}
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

          {/* Live thinking steps while sending */}
          {sending && thinkingSteps.length > 0 && (
            <ThinkingStepsDisplay
              steps={thinkingSteps}
              show={showThinking}
              onToggle={() => setShowThinking(!showThinking)}
            />
          )}

          {/* Thinking steps from last completed turn (if the user just answered) */}
          {!sending && thinkingSteps.length > 0 && messages.length >= 2 && messages[messages.length - 1].role === 'assistant' && (
            <ThinkingStepsDisplay
              steps={thinkingSteps}
              show={showThinking}
              onToggle={() => setShowThinking(!showThinking)}
            />
          )}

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

/** A collapsible timeline of the AI's thinking/tool-call steps. */
function ThinkingStepsDisplay({ steps, show, onToggle }: { steps: ThinkingStep[]; show: boolean; onToggle: () => void }) {
  const endRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [steps])

  // Count types for the summary label
  const toolCalls = steps.filter(s => s.type === 'tool_call').length
  const rounds = steps.filter(s => s.type === 'progress')

  return (
    <div className={`thinking-steps ${show ? 'expanded' : 'collapsed'}`}>
      <button className="thinking-toggle" onClick={onToggle} title={show ? '收起思考过程' : '展开思考过程'}>
        <span className="thinking-icon">{show ? '▼' : '▶'}</span>
        <span className="thinking-label">
          思考过程
          {rounds.length > 0 && (
            <span className="thinking-round"> · 第 {rounds[rounds.length - 1].round} 轮</span>
          )}
          {toolCalls > 0 && <span className="thinking-calls"> · {toolCalls} 次查询</span>}
        </span>
      </button>

      {show && (
        <div className="thinking-steps-list">
          {steps.map((step, i) => (
            <div key={i} className={`thinking-step type-${step.type}`}>
              {step.type === 'progress' && (
                <span className="step-text step-progress">🔄 第 {step.round}/{step.total} 轮</span>
              )}
              {step.type === 'thinking' && (
                <span className="step-text step-thinking">💭 {step.content}</span>
              )}
              {step.type === 'tool_call' && (() => {
                const { icon, label } = toolLabel(step.tool)
                return (
                  <span className="step-text step-tool-call">
                    {icon} {label}
                    <span className="step-args"> · {formatArgs(step.tool, step.args)}</span>
                  </span>
                )
              })()}
              {step.type === 'tool_result' && (
                <span className="step-text step-tool-result">✅ {step.summary}</span>
              )}
            </div>
          ))}
          <div ref={endRef} />
        </div>
      )}
    </div>
  )
}
