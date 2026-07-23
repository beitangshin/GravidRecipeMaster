import { useEffect, useState } from 'react'
import { api } from '../api'

const SLOTS = [
  { value: 'BREAKFAST', label: '早餐' },
  { value: 'LUNCH', label: '午餐' },
  { value: 'DINNER', label: '晚餐' },
]
const DAY_LABELS = ['周一', '周二', '周三', '周四', '周五', '周六', '周日']

export default function Planner() {
  const [plan, setPlan] = useState<any>(null)
  const [items, setItems] = useState<any[]>([])
  const [message, setMessage] = useState('')

  async function load() {
    const result = await api.week()
    setPlan(result.plan)
    setItems(result.items || [])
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
    setMessage('生成中…')
    const result = await api.generateShoppingList(plan?.start_date)
    setMessage((result as any).ok ? '购物清单已生成，前往「购物清单」页面查看' : '生成失败')
  }

  async function clearWeek() {
    if (!plan) return
    await api.clearWeek(plan.start_date)
    load()
  }

  if (!plan) return <p>加载中…</p>

  return (
    <div>
      <div className="page-header">
        <h1>我的周食谱</h1>
        <p>{plan.start_date} ~ {plan.end_date} · 已安排 {items.length} / 21 餐</p>
      </div>

      <div className="panel">
        <div style={{ display: 'flex', gap: 10, marginBottom: 16 }}>
          <button className="primary" onClick={generateShoppingList}>一键生成购物清单</button>
          <button onClick={clearWeek}>清空本周</button>
        </div>
        {message && <p style={{ fontSize: 13, color: 'var(--muted)' }}>{message}</p>}

        <div className="week-grid">
          {DAY_LABELS.map((label, dayOffset) => (
            <div className="day-row" key={label}>
              <div className="day-label">{label}</div>
              {SLOTS.map((slot) => {
                const item = findItem(dayOffset, slot.value)
                return (
                  <div className="slot-row" key={slot.value}>
                    <span>{slot.label}</span>
                    {item ? (
                      <span style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                        <a href={`/recipes/${item.recipe_id}`}>{item.recipe?.title_zh || item.recipe?.title_sv || `#${item.recipe_id}`}</a>
                        <button onClick={() => removeMeal(dayOffset, slot.value)}>移除</button>
                      </span>
                    ) : (
                      <span style={{ color: 'var(--muted)' }}>
                        未安排（可在食谱浏览/AI 助手页面点击"加入本周"选择{label}{slot.label}）
                      </span>
                    )}
                  </div>
                )
              })}
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}
