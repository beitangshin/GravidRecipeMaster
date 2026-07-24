import { useEffect, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'
import { useLanguage } from '../i18n/LanguageContext'

export default function RecipeDetail() {
  const { id } = useParams()
  const recipeId = Number(id)
  const navigate = useNavigate()
  const [data, setData] = useState<any>(null)
  const [isFavorite, setIsFavorite] = useState(false)
  const [showAdd, setShowAdd] = useState(false)
  const { lang, t } = useLanguage()

  useEffect(() => {
    api.recipeDetails(recipeId).then(setData)
    api.isFavorite(recipeId).then((r) => setIsFavorite(r.favorite))
  }, [recipeId])

  if (!data) return <p>{t('recipes.loading')}</p>
  if (!data.ok) return <p>{data.error || t('detail.notFound')}</p>

  const recipe = data.recipe
  const title =
    lang === 'en'
      ? recipe.title_en || recipe.title_zh || recipe.title_sv
      : lang === 'sv'
        ? recipe.title_sv || recipe.title_en || recipe.title_zh
        : recipe.title_zh || recipe.title_sv || recipe.title_en

  async function toggleFavorite() {
    const result = await api.toggleFavorite(recipeId)
    setIsFavorite(result.favorite)
  }

  return (
    <div>
      <div className="panel">
        <button onClick={() => navigate(-1)}>{t('detail.back')}</button>
        {recipe.image_url && (
          <img
            src={recipe.image_url}
            alt={title}
            style={{ width: '100%', maxHeight: 320, objectFit: 'cover', borderRadius: 12, margin: '12px 0' }}
            onError={(e) => { (e.target as HTMLImageElement).style.display = 'none' }}
          />
        )}
        <h1 style={{ marginBottom: 4 }}>{title}</h1>
        <p style={{ color: 'var(--muted)', fontSize: 13 }}>
          {recipe.source} · {recipe.servings ? t('detail.servings', { n: recipe.servings }) : t('detail.servingsUnknown')} · {recipe.total_minutes ? t('detail.minutes', { n: recipe.total_minutes }) : t('detail.timeUnknown')}
        </p>
        <p>
          {recipe.pregnancy_status === 'SAFE' ? t('detail.safe') : t('detail.needsMod')} · {recipe.safety_confidence} {t('detail.confidence')}
        </p>
        <div style={{ display: 'flex', gap: 10, margin: '14px 0' }}>
          {recipe.canonical_url && <a href={recipe.canonical_url} target="_blank" rel="noreferrer"><button>{t('detail.originalPage')}</button></a>}
          <button onClick={toggleFavorite}>{isFavorite ? t('fav.saved') : t('fav.save')}</button>
          <button className="primary" onClick={() => setShowAdd(true)}>{t('detail.addToWeek')}</button>
        </div>

        {recipe.description && <p>{lang === 'zh' && recipe.description_zh ? recipe.description_zh : recipe.description}</p>}

        {recipe.required_modifications?.length > 0 && (
          <div style={{ background: '#fff0e8', color: '#9b4632', padding: 12, borderRadius: 12, marginBottom: 14 }}>
            <b>{t('detail.modifications')}</b>
            <ul>{recipe.required_modifications.map((m: string, i: number) => <li key={i}>{m}</li>)}</ul>
          </div>
        )}

        <h3>{t('detail.ingredients')}</h3>
        <ul>
          {(data.ingredients || []).map((ing: any, i: number) => (
            <li key={i}>
              {ing.preparation_note && <b>{ing.preparation_note}: </b>}
              {lang === 'zh' && ing.original_text_zh ? ing.original_text_zh : ing.original_text}
              {ing.supermarket_label_sv && <span style={{ color: 'var(--muted)' }}> ({ing.supermarket_label_sv})</span>}
            </li>
          ))}
        </ul>

        <h3>{t('detail.steps')}</h3>
        {(data.steps || []).length === 0 ? (
          <p style={{ color: '#9b4632' }}>{t('detail.noSteps')}</p>
        ) : (
          <ol>{data.steps.map((s: any) => <li key={s.position}>{lang === 'zh' && s.instruction_zh ? s.instruction_zh : s.instruction}</li>)}</ol>
        )}

        <h3>{t('detail.scores')}</h3>
        <p>{t('home.scoreOverall')} {recipe.overall_score?.toFixed(1)} · {t('home.scoreProtein')} {recipe.protein_score} · {t('home.scoreIron')} {recipe.iron_score} · {t('home.scoreFiber')} {recipe.fiber_score}</p>
      </div>

      {showAdd && <AddToPlanModal recipeId={recipeId} onClose={() => setShowAdd(false)} />}
    </div>
  )
}
