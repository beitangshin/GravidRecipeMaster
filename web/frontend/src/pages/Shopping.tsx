import { useEffect, useState } from 'react'
import { api } from '../api'

export default function Shopping() {
  const [items, setItems] = useState<any[]>([])

  async function load() {
    const result = await api.shoppingList()
    setItems(result.items || [])
  }

  useEffect(() => {
    load()
  }, [])

  async function toggle(id: number, checked: boolean) {
    await api.toggleShoppingItem(id, !checked)
    load()
  }

  const grouped: Record<string, any[]> = {}
  items.forEach((item) => {
    grouped[item.department] = grouped[item.department] || []
    grouped[item.department].push(item)
  })

  return (
    <div>
      <div className="page-header">
        <h1>购物清单</h1>
        <p>根据本周计划自动汇总配料；在「每周计划」页面点击"一键生成购物清单"刷新。</p>
      </div>

      <div className="panel">
        {items.length === 0 && <p style={{ color: 'var(--muted)' }}>暂无购物清单，请先在「每周计划」页面生成。</p>}
        {Object.entries(grouped).map(([department, deptItems]) => (
          <div key={department} style={{ marginBottom: 16 }}>
            <h3>{department}</h3>
            {deptItems.map((item) => (
              <div key={item.id} className={`shopping-item ${item.checked ? 'checked' : ''}`}>
                <input type="checkbox" checked={!!item.checked} onChange={() => toggle(item.id, item.checked)} />
                <div>
                  <div className="display-name">{item.display_name}</div>
                  <div style={{ fontSize: 12, color: 'var(--muted)' }}>{item.recipe_references.join(' · ')}</div>
                </div>
              </div>
            ))}
          </div>
        ))}
      </div>
    </div>
  )
}
