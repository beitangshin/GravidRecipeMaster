import { useEffect, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { api, AuthRequiredError, recipeTitle, type Recipe } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'
import { useLanguage } from '../i18n/LanguageContext'

export default function Recipes() {
  const [searchParams, setSearchParams] = useSearchParams()
  const [query, setQuery] = useState(searchParams.get('q') || '')
  const [items, setItems] = useState<Recipe[]>([])
  const [total, setTotal] = useState(0)
  const [page, setPage] = useState(0)
  const [pageCount, setPageCount] = useState(1)
  const [summary, setSummary] = useState('')
  const [showFavorites, setShowFavorites] = useState(searchParams.get('fav') === '1')
  const [history, setHistory] = useState<string[]>([])
  const [favoriteIds, setFavoriteIds] = useState<Set<number>>(new Set())
  const [addingRecipeId, setAddingRecipeId] = useState<number | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const navigate = useNavigate()
  const { lang, t } = useLanguage()

  async function runQuery(nextPage = 0, favorites = showFavorites, q = query) {
    setLoading(true)
    setSearchParams(favorites ? { fav: '1', page: String(nextPage) } : { q, page: String(nextPage) }, { replace: true })
    const result = favorites ? await api.favorites(nextPage, 8) : await api.searchRecipes(q, nextPage, 8)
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
    const initialPage = Number(searchParams.get('page')) || 0
    runQuery(initialPage, searchParams.get('fav') === '1', searchParams.get('q') || '')
    refreshHistory()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  async function toggleFavoritesView() {
    const next = !showFavorites
    setShowFavorites(next)
    await runQuery(0, next)
  }

  async function toggleFavorite(recipeId: number) {
    try {
      const result = await api.toggleFavorite(recipeId)
      setFavoriteIds((prev) => {
        const next = new Set(prev)
        if (result.favorite) next.add(recipeId)
        else next.delete(recipeId)
        return next
      })
      if (showFavorites) runQuery(page, true)
    } catch (e) {
      if (e instanceof AuthRequiredError) setError(t('account.loginRequired'))
      else throw e
    }
  }

  return (
    <div>
      <div className="page-header">
        <h1>{t('recipes.title')}</h1>
        <p>{t('recipes.subtitle')}</p>
      </div>

      <div className="panel">
        <div className="search-row">
          <input
            placeholder={t('recipes.searchPlaceholder')}
            value={query}
            disabled={showFavorites}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && runQuery(0, false)}
          />
          <button className="primary" disabled={showFavorites} onClick={() => runQuery(0, false)}>{t('recipes.search')}</button>
          <button className={showFavorites ? 'toggle active' : 'toggle'} onClick={toggleFavoritesView}>
            {showFavorites ? '★' : '☆'} {t('recipes.myFavorites')}
          </button>
        </div>

        {history.length > 0 && !showFavorites && (
          <div className="history-row">
            {history.map((q) => (
              <button key={q} className="history-chip" onClick={() => { setQuery(q); runQuery(0, false, q) }}>
                🕘 {q}
              </button>
            ))}
          </div>
        )}

        <div className="metrics">
          <div className="metric blue">
            <div className="value">{total.toLocaleString()}</div>
            <div className="label">{t('recipes.resultCount')}</div>
          </div>
        </div>

        <p style={{ fontSize: 13, color: 'var(--muted)' }}>{t('recipes.totalSummary', { total: total.toLocaleString(), summary })}</p>
        {error && <p style={{ color: 'var(--accent)' }}>{error}</p>}

        {loading && <p style={{ color: 'var(--muted)' }}>{t('recipes.loading')}</p>}
        {!loading && items.length === 0 && (
          <p style={{ color: 'var(--muted)' }}>
            {showFavorites ? t('recipes.noFavorites') : t('recipes.noResults')}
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
                <div className="title">{recipeTitle(recipe, lang)}</div>
                <div className="meta">
                  {recipe.source} · {recipe.total_minutes} {t('home.minutes')} · {t('home.scoreOverall')} {recipe.overall_score?.toFixed(1)}
                </div>
              </div>
            </div>
            <div className="actions" onClick={(e) => e.stopPropagation()}>
              <span className="badge">{recipe.pregnancy_status === 'SAFE' ? t('recipes.passed') : recipe.pregnancy_status}</span>
              <button className="primary" onClick={() => setAddingRecipeId(recipe.id)}>{t('recipes.addToWeek')}</button>
              <button onClick={() => toggleFavorite(recipe.id)}>{favoriteIds.has(recipe.id) ? '★' : '☆'}</button>
            </div>
          </div>
        ))}

        {!showFavorites && (
          <div className="pagination">
            <button disabled={page <= 0} onClick={() => runQuery(page - 1, false)}>{t('recipes.prevPage')}</button>
            <span style={{ fontSize: 13 }}>{t('recipes.pageOf', { page: page + 1, count: pageCount })}</span>
            <button disabled={page >= pageCount - 1} onClick={() => runQuery(page + 1, false)}>{t('recipes.nextPage')}</button>
          </div>
        )}
      </div>

      {addingRecipeId !== null && (
        <AddToPlanModal recipeId={addingRecipeId} onClose={() => setAddingRecipeId(null)} />
      )}
    </div>
  )
}
