import { useState, type CSSProperties } from 'react'
import { api, AuthRequiredError } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

function currentWeekStart(): string {
  const today = new Date()
  const day = (today.getDay() + 6) % 7
  const monday = new Date(today)
  monday.setDate(today.getDate() - day)
  return monday.toISOString().slice(0, 10)
}

function dateForOffset(weekStart: string, offset: number): string {
  const start = new Date(weekStart + 'T12:00:00')
  start.setDate(start.getDate() + offset)
  return start.toISOString().slice(0, 10)
}

export default function AddToPlanModal({ recipeId, onClose }: { recipeId: number; onClose: () => void }) {
  const [dayOffset, setDayOffset] = useState(0)
  const [slot, setSlot] = useState('DINNER')
  const [status, setStatus] = useState<string>('')
  const { t } = useLanguage()

  const SLOTS = [
    { value: 'BREAKFAST', label: t('planner.breakfast') },
    { value: 'LUNCH', label: t('planner.lunch') },
    { value: 'DINNER', label: t('planner.dinner') },
  ]
  const DAY_KEYS = ['planner.mon', 'planner.tue', 'planner.wed', 'planner.thu', 'planner.fri', 'planner.sat', 'planner.sun']

  const weekStart = currentWeekStart()

  async function handleAdd() {
    setStatus(t('modal.saving'))
    try {
      const mealDate = dateForOffset(weekStart, dayOffset)
      const result = await api.setMeal({ week_start: weekStart, meal_date: mealDate, meal_slot: slot, recipe_id: recipeId })
      if ((result as any).ok) {
        setStatus(t('modal.saved'))
        setTimeout(onClose, 900)
      } else {
        setStatus((result as any).error || t('modal.saveFailed'))
      }
    } catch (e) {
      setStatus(e instanceof AuthRequiredError ? t('account.loginRequired') : t('modal.saveFailed'))
    }
  }

  return (
    <div style={overlayStyle} onClick={onClose}>
      <div style={modalStyle} onClick={(e) => e.stopPropagation()}>
        <h3 style={{ marginTop: 0 }}>{t('modal.addToWeek')}</h3>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
          {DAY_KEYS.map((dayKey, index) => (
            <button
              key={dayKey}
              className={dayOffset === index ? 'toggle active' : ''}
              onClick={() => setDayOffset(index)}
            >
              {t(dayKey)}
            </button>
          ))}
        </div>
        <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
          {SLOTS.map((s) => (
            <button key={s.value} className={slot === s.value ? 'toggle active' : ''} onClick={() => setSlot(s.value)}>
              {s.label}
            </button>
          ))}
        </div>
        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
          <button onClick={onClose}>{t('modal.cancel')}</button>
          <button className="primary" onClick={handleAdd}>{t('modal.confirm')}</button>
        </div>
        {status && <p style={{ marginTop: 10, fontSize: 13, color: '#6a7b71' }}>{status}</p>}
      </div>
    </div>
  )
}

const overlayStyle: CSSProperties = {
  position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.35)',
  display: 'flex', alignItems: 'center', justifyContent: 'center', zIndex: 50,
}

const modalStyle: CSSProperties = {
  background: 'white', borderRadius: 18, padding: 24, width: 360, maxWidth: '90vw',
}
