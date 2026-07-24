import { useEffect, useState } from 'react'
import { api } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

export default function Dictionary() {
  const [query, setQuery] = useState('')
  const [items, setItems] = useState<any[]>([])
  const [total, setTotal] = useState(0)
  const [page, setPage] = useState(0)
  const [pageCount, setPageCount] = useState(1)
  const [loading, setLoading] = useState(true)
  const { t } = useLanguage()

  async function run(nextPage = 0) {
    setLoading(true)
    const result = await api.dictionary(query, nextPage, 8)
    setItems(result.items || [])
    setTotal(result.total || 0)
    setPage(result.page || 0)
    setPageCount(result.page_count || 1)
    setLoading(false)
  }

  useEffect(() => {
    run(0)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  return (
    <div>
      <div className="page-header">
        <h1>{t('dictionary.title')}</h1>
        <p>{t('dictionary.subtitle')}</p>
      </div>
      <div className="panel">
        <div className="search-row">
          <input placeholder={t('dictionary.searchPlaceholder')} value={query} onChange={(e) => setQuery(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && run(0)} />
          <button className="primary" onClick={() => run(0)}>{t('dictionary.search')}</button>
        </div>
        <p style={{ fontSize: 13, color: 'var(--muted)' }}>{t('dictionary.totalCount', { total: total.toLocaleString() })}</p>
        {loading && <p style={{ color: 'var(--muted)' }}>{t('recipes.loading')}</p>}
        {!loading && items.length === 0 && <p style={{ color: 'var(--muted)' }}>{t('dictionary.noResults')}</p>}
        {!loading && items.map((item) => (
          <div className="recipe-row" key={item.id} style={{ cursor: 'default' }}>
            <div>
              <div className="title">{item.chinese_simplified}</div>
              <div className="meta">{item.english} · {item.swedish} · {t('dictionary.supermarketLabel', { label: item.supermarket_label_sv })}</div>
            </div>
            <span className="badge">{item.category}</span>
          </div>
        ))}
        <div className="pagination">
          <button disabled={page <= 0} onClick={() => run(page - 1)}>{t('recipes.prevPage')}</button>
          <span style={{ fontSize: 13 }}>{t('recipes.pageOf', { page: page + 1, count: pageCount })}</span>
          <button disabled={page >= pageCount - 1} onClick={() => run(page + 1)}>{t('recipes.nextPage')}</button>
        </div>
      </div>
    </div>
  )
}
