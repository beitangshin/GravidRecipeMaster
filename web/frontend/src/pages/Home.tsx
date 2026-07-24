import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api, recipeTitle, type Recipe } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

export default function Home() {
  const [items, setItems] = useState<Recipe[]>([])
  const [index, setIndex] = useState(0)
  const navigate = useNavigate()
  const { lang, t } = useLanguage()

  useEffect(() => {
    api.dailyFeatured(8).then((result) => setItems(result.items || []))
  }, [])

  const featured = items[index]

  return (
    <div>
      <div className="page-header">
        <h1>{t('home.title')}</h1>
        <p>{t('home.subtitle')}</p>
      </div>

      {featured && (
        <div className="panel">
          {featured.image_url && (
            <img
              src={featured.image_url}
              alt={recipeTitle(featured, lang)}
              style={{ width: '100%', maxHeight: 260, objectFit: 'cover', borderRadius: 12, marginBottom: 12 }}
              onError={(e) => { (e.target as HTMLImageElement).style.display = 'none' }}
            />
          )}
          <div className="badge">{t('home.featuredBadge')} · {featured.total_minutes} {t('home.minutes')}</div>
          <h2 style={{ margin: '10px 0' }}>{recipeTitle(featured, lang)}</h2>
          <p style={{ color: 'var(--muted)', fontSize: 13 }}>
            {t('home.scoreOverall')} {featured.overall_score?.toFixed(1)} · {t('home.scoreProtein')} {featured.protein_score} · {t('home.scoreIron')} {featured.iron_score} · {t('home.scoreFiber')} {featured.fiber_score}
          </p>
          <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
            <button className="primary" onClick={() => navigate(`/recipes/${featured.id}`)}>{t('home.viewRecipe')}</button>
            <button disabled={index === 0} onClick={() => setIndex((i) => Math.max(0, i - 1))}>‹</button>
            <span style={{ fontSize: 13 }}>{index + 1} / {items.length}</span>
            <button disabled={index >= items.length - 1} onClick={() => setIndex((i) => Math.min(items.length - 1, i + 1))}>›</button>
          </div>
        </div>
      )}

      <div className="metrics">
        <div className="metric green">
          <div className="value">23,426</div>
          <div className="label">{t('home.metricRecipes')}</div>
        </div>
        <div className="metric gold">
          <div className="value">SAFE / SAFE_WITH_MOD</div>
          <div className="label">{t('home.metricSafe')}</div>
        </div>
        <div className="metric blue">
          <div className="value">DeepSeek</div>
          <div className="label">{t('home.metricAi')}</div>
        </div>
      </div>

      <div className="panel">
        <p>{t('home.disclaimer')}</p>
      </div>
    </div>
  )
}
