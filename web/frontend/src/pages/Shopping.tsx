import { useEffect, useState } from 'react'
import { api, AuthRequiredError } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

export default function Shopping() {
  const [items, setItems] = useState<any[]>([])
  const [error, setError] = useState('')
  const { t } = useLanguage()

  async function load() {
    const result = await api.shoppingList()
    setItems(result.items || [])
  }

  useEffect(() => {
    load()
  }, [])

  async function toggle(id: number, checked: boolean) {
    try {
      await api.toggleShoppingItem(id, !checked)
      load()
    } catch (e) {
      if (e instanceof AuthRequiredError) setError(t('account.loginRequired'))
      else throw e
    }
  }

  const grouped: Record<string, any[]> = {}
  items.forEach((item) => {
    grouped[item.department] = grouped[item.department] || []
    grouped[item.department].push(item)
  })

  return (
    <div>
      <div className="page-header">
        <h1>{t('shopping.title')}</h1>
        <p>{t('shopping.subtitle')}</p>
      </div>

      <div className="panel">
        {error && <p style={{ color: 'var(--accent)' }}>{error}</p>}
        {items.length === 0 && <p style={{ color: 'var(--muted)' }}>{t('shopping.empty')}</p>}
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
