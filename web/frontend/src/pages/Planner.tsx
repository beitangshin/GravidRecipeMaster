import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api, AuthRequiredError } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

export default function Planner() {
  const [plan, setPlan] = useState<any>(null)
  const [items, setItems] = useState<any[]>([])
  const [message, setMessage] = useState('')
  const [needsLogin, setNeedsLogin] = useState(false)
  const { lang, t } = useLanguage()

  const SLOTS = [
    { value: 'BREAKFAST', label: t('planner.breakfast') },
    { value: 'LUNCH', label: t('planner.lunch') },
    { value: 'DINNER', label: t('planner.dinner') },
  ]
  const DAY_KEYS = ['planner.mon', 'planner.tue', 'planner.wed', 'planner.thu', 'planner.fri', 'planner.sat', 'planner.sun']

  async function load() {
    try {
      const result = await api.week()
      setPlan(result.plan)
      setItems(result.items || [])
    } catch (e) {
      if (e instanceof AuthRequiredError) setNeedsLogin(true)
      else throw e
    }
  }

  useEffect(() => {
    load()
  }, [])

  function findItem(dayOffset: number, slot: string) {
    if (!plan) return null
    const start = new Date(plan.start_date + 'T12:00:00')
    start.setDate(start.getDate() + dayOffset)
    const dateStr = start.toISOString().slice(0, 10)
    return items.find((i) => i.meal_date === dateStr && i.meal_slot === slot)
  }

  async function removeMeal(dayOffset: number, slot: string) {
    if (!plan) return
    const start = new Date(plan.start_date + 'T12:00:00')
    start.setDate(start.getDate() + dayOffset)
    const dateStr = start.toISOString().slice(0, 10)
    await api.removeMeal({ week_start: plan.start_date, meal_date: dateStr, meal_slot: slot })
    load()
  }

  async function generateShoppingList() {
    setMessage(t('planner.generating'))
    const result = await api.generateShoppingList(plan?.start_date)
    setMessage((result as any).ok ? t('planner.generateOk') : t('planner.generateFail'))
  }

  async function clearWeek() {
    if (!plan) return
    await api.clearWeek(plan.start_date)
    load()
  }

  if (needsLogin) return <p style={{ color: 'var(--muted)' }}>{t('account.loginRequired')}</p>
  if (!plan) return <p>{t('recipes.loading')}</p>

  function recipeTitleFor(recipe: any) {
    if (!recipe) return ''
    if (lang === 'en') return recipe.title_en || recipe.title_zh || recipe.title_sv
    if (lang === 'sv') return recipe.title_sv || recipe.title_en || recipe.title_zh
    return recipe.title_zh || recipe.title_sv || recipe.title_en
  }

  return (
    <div>
      <div className="page-header">
        <h1>{t('planner.title')}</h1>
        <p>{t('planner.subtitle', { start: plan.start_date, end: plan.end_date, n: items.length })}</p>
      </div>

      <div className="panel">
        <div style={{ display: 'flex', gap: 10, marginBottom: 16 }}>
          <button className="primary" onClick={generateShoppingList}>{t('planner.generateShopping')}</button>
          <button onClick={clearWeek}>{t('planner.clearWeek')}</button>
        </div>
        {message && <p style={{ fontSize: 13, color: 'var(--muted)' }}>{message}</p>}

        <div className="week-grid">
          {DAY_KEYS.map((dayKey, dayOffset) => {
            const label = t(dayKey)
            return (
              <div className="day-row" key={dayKey}>
                <div className="day-label">{label}</div>
                {SLOTS.map((slot) => {
                  const item = findItem(dayOffset, slot.value)
                  return (
                    <div className="slot-row" key={slot.value}>
                      <span>{slot.label}</span>
                      {item ? (
                        <span style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                          <Link to={`/recipes/${item.recipe_id}`}>{recipeTitleFor(item.recipe) || `#${item.recipe_id}`}</Link>
                          <button onClick={() => removeMeal(dayOffset, slot.value)}>{t('planner.remove')}</button>
                        </span>
                      ) : (
                        <span style={{ color: 'var(--muted)' }}>
                          {t('planner.unplanned', { day: label, slot: slot.label })}
                        </span>
                      )}
                    </div>
                  )
                })}
              </div>
            )
          })}
        </div>
      </div>
    </div>
  )
}
