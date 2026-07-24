import { useEffect, useState } from 'react'
import { api } from '../api'
import { useLanguage } from '../i18n/LanguageContext'

export default function Review() {
  const [query, setQuery] = useState('')
  const [items, setItems] = useState<any[]>([])
  const [total, setTotal] = useState(0)
  const [page, setPage] = useState(0)
  const [pageCount, setPageCount] = useState(1)
  const [loading, setLoading] = useState(true)
  const { lang, t } = useLanguage()

  async function run(nextPage = 0) {
    setLoading(true)
    const result = await api.reviewQueue(query, nextPage, 8)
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

  function titleFor(item: any) {
    if (lang === 'en') return item.title_en || item.title_zh || item.title_sv
    if (lang === 'sv') return item.title_sv || item.title_en || item.title_zh
    return item.title_zh || item.title_sv || item.title_en
  }

  return (
    <div>
      <div className="page-header">
        <h1>{t('review.title')}</h1>
        <p>{t('review.subtitle')}</p>
      </div>
      <div className="panel">
        <div className="search-row">
          <input placeholder={t('review.searchPlaceholder')} value={query} onChange={(e) => setQuery(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && run(0)} />
          <button className="primary" onClick={() => run(0)}>{t('review.search')}</button>
        </div>
        <p style={{ fontSize: 13, color: 'var(--muted)' }}>{t('review.totalCount', { total: total.toLocaleString() })}</p>
        {loading && <p style={{ color: 'var(--muted)' }}>{t('recipes.loading')}</p>}
        {!loading && items.length === 0 && <p style={{ color: 'var(--muted)' }}>{t('review.noResults')}</p>}
        {!loading && items.map((item) => (
          <div className="recipe-row" key={item.queue_id} style={{ cursor: 'default' }}>
            <div>
              <div className="title">{titleFor(item)}</div>
              <div className="meta">{item.review_type} · {t('review.priority', { n: item.priority })} · {item.reason}</div>
            </div>
            <span className="badge">{item.queue_status}</span>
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
