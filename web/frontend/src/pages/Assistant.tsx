import { useEffect, useRef, useState } from 'react'
import ReactMarkdown from 'react-markdown'
import remarkGfm from 'remark-gfm'
import { api, type Recipe } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'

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
        <span className="badge" style={{ marginBottom: 6, display: 'inline-block' }}>DEEPSEEK + LOCAL KNOWLEDGE</span>
        <h1>AI 菜谱助手</h1>
        <p>菜谱与指南证据均在服务器端查询本地数据库；DeepSeek Key 和提示词模板从不下发到浏览器。</p>
      </div>

      <div className="panel">
        <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 12 }}>
          <span className="badge">
            {status?.configured ? 'DeepSeek 已配置' : '未配置 API Key'} · {status?.database_available ? '数据库正常' : '数据库不可用'}
          </span>
          <button onClick={newConversation}>↺ 新会话</button>
        </div>

        <p style={{ fontSize: 12, color: 'var(--muted)', marginTop: 0 }}>
          提示：本地优先，只把命中的菜谱或指南片段发给 DeepSeek；资料不足、过期或明确要求最新时才联网。未读取来源时禁止声称已核实。
        </p>

        <div className="chat-transcript">
          {messages.length === 0 && (
            <p style={{ color: 'var(--muted)' }}>
              可以直接问："我想吃 30 分钟内、补铁又不容易便秘的牛肉菜" 或 "帮我生成一周晚餐计划并保存"。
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
                    const title = recipe ? recipe.title_zh || recipe.title_sv : `#${id}`
                    return (
                      <span key={id} style={{ display: 'inline-flex', gap: 6, alignItems: 'center', background: '#fff', borderRadius: 10, padding: '4px 8px' }}>
                        <a href={`/recipes/${id}`}>查看 {title}</a>
                        <button onClick={() => setAddingRecipeId(id)}>＋ 加入本周</button>
                        <button onClick={() => toggleFavorite(id)}>{favoriteIds.has(id) ? '★ 已收藏' : '☆ 收藏'}</button>
                      </span>
                    )
                  })}
                </div>
              )}
            </div>
          ))}
          {error && <div className="chat-message assistant" style={{ background: '#fbe3de', color: '#9b4632' }}>错误：{error}</div>}
          <div ref={bottomRef} />
        </div>

        <div className="search-row">
          <input
            placeholder="描述口味、食材、忌口、时间和营养目标…"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && send()}
            disabled={sending}
          />
          <button className="primary" onClick={send} disabled={sending || !status?.configured}>
            {sending ? '查询中…' : '发送'}
          </button>
        </div>
      </div>

      {addingRecipeId !== null && (
        <AddToPlanModal recipeId={addingRecipeId} onClose={() => setAddingRecipeId(null)} />
      )}
    </div>
  )
}
