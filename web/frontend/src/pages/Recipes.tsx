import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api, recipeTitle, type Recipe } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'

export default function Recipes() {
  const [query, setQuery] = useState('')
  const [items, setItems] = useState<Recipe[]>([])
  const [total, setTotal] = useState(0)
  const [page, setPage] = useState(0)
  const [pageCount, setPageCount] = useState(1)
  const [summary, setSummary] = useState('')
  const [showFavorites, setShowFavorites] = useState(false)
  const [history, setHistory] = useState<string[]>([])
  const [favoriteIds, setFavoriteIds] = useState<Set<number>>(new Set())
  const [addingRecipeId, setAddingRecipeId] = useState<number | null>(null)
  const [loading, setLoading] = useState(true)
  const navigate = useNavigate()

  async function runQuery(nextPage = 0, favorites = showFavorites) {
    setLoading(true)
    const result = favorites ? await api.favorites(nextPage, 8) : await api.searchRecipes(query, nextPage, 8)
    const nextItems = result.items || []
    setItems(nextItems)
    setTotal(result.total || 0)
    setPage(result.page || 0)
    setPageCount(result.page_count || 1)
    setSummary(result.summary || '')
    setLoading(false)
    if (!favorites) refreshHistory()
    const status = await api.favoritesStatus(nextItems.map((item) => item.id))
    setFavoriteIds(new Set(status.favorite_ids))
  }

  async function refreshHistory() {
    const result = await api.searchHistory()
    setHistory(result.queries || [])
  }

  useEffect(() => {
    runQuery(0, false)
    refreshHistory()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  async function toggleFavoritesView() {
    const next = !showFavorites
    setShowFavorites(next)
    await runQuery(0, next)
  }

  async function toggleFavorite(recipeId: number) {
    const result = await api.toggleFavorite(recipeId)
    setFavoriteIds((prev) => {
      const next = new Set(prev)
      if (result.favorite) next.add(recipeId)
      else next.delete(recipeId)
      return next
    })
    if (showFavorites) runQuery(page, true)
  }

  return (
    <div>
      <div className="page-header">
        <h1>食谱浏览</h1>
        <p>可组合菜名、任意食材、中英瑞别名、营养目标、耗时、忌口和烹饪类型；结果来自 23,426 道真实菜谱。</p>
      </div>

      <div className="panel">
        <div className="search-row">
          <input
            placeholder="例如：30分钟内、高纤维、无乳糖、不要洋葱的鸡肉"
            value={query}
            disabled={showFavorites}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && runQuery(0, false)}
          />
          <button className="primary" disabled={showFavorites} onClick={() => runQuery(0, false)}>搜索</button>
          <button className={showFavorites ? 'toggle active' : 'toggle'} onClick={toggleFavoritesView}>
            {showFavorites ? '★' : '☆'} 我的收藏
          </button>
        </div>

        {history.length > 0 && !showFavorites && (
          <div className="history-row">
            {history.map((q) => (
              <button key={q} className="history-chip" onClick={() => { setQuery(q); runQuery(0, false) }}>
                🕘 {q}
              </button>
            ))}
          </div>
        )}

        <div className="metrics">
          <div className="metric blue">
            <div className="value">{total.toLocaleString()}</div>
            <div className="label">查询结果</div>
          </div>
        </div>

        <p style={{ fontSize: 13, color: 'var(--muted)' }}>共 {total.toLocaleString()} 条 · {summary}</p>

        {loading && <p style={{ color: 'var(--muted)' }}>加载中…</p>}
        {!loading && items.length === 0 && (
          <p style={{ color: 'var(--muted)' }}>
            {showFavorites ? '还没有收藏任何食谱，去食谱列表点 ☆ 试试。' : '没有匹配的食谱，换个关键词试试。'}
          </p>
        )}

        {!loading && items.map((recipe) => (
          <div key={recipe.id} className="recipe-row" onClick={() => navigate(`/recipes/${recipe.id}`)}>
            <div style={{ display: 'flex', gap: 12, alignItems: 'center' }}>
              {recipe.image_url && (
                <img
                  src={recipe.image_url}
                  alt=""
                  style={{ width: 56, height: 56, objectFit: 'cover', borderRadius: 8, flexShrink: 0 }}
                  onError={(e) => { (e.target as HTMLImageElement).style.display = 'none' }}
                />
              )}
              <div>
                <div className="title">{recipeTitle(recipe)}</div>
                <div className="meta">
                  {recipe.source} · {recipe.total_minutes} 分钟 · 综合 {recipe.overall_score?.toFixed(1)}
                </div>
              </div>
            </div>
            <div className="actions" onClick={(e) => e.stopPropagation()}>
              <span className="badge">{recipe.pregnancy_status === 'SAFE' ? '初筛通过' : recipe.pregnancy_status}</span>
              <button className="primary" onClick={() => setAddingRecipeId(recipe.id)}>＋ 加入本周</button>
              <button onClick={() => toggleFavorite(recipe.id)}>{favoriteIds.has(recipe.id) ? '★' : '☆'}</button>
            </div>
          </div>
        ))}

        {!showFavorites && (
          <div className="pagination">
            <button disabled={page <= 0} onClick={() => runQuery(page - 1, false)}>‹ 上一页</button>
            <span style={{ fontSize: 13 }}>第 {page + 1} / {pageCount} 页</span>
            <button disabled={page >= pageCount - 1} onClick={() => runQuery(page + 1, false)}>下一页 ›</button>
          </div>
        )}
      </div>

      {addingRecipeId !== null && (
        <AddToPlanModal recipeId={addingRecipeId} onClose={() => setAddingRecipeId(null)} />
      )}
    </div>
  )
}
