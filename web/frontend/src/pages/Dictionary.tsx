import { useEffect, useState } from 'react'
import { api } from '../api'

export default function Dictionary() {
  const [query, setQuery] = useState('')
  const [items, setItems] = useState<any[]>([])
  const [total, setTotal] = useState(0)
  const [page, setPage] = useState(0)
  const [pageCount, setPageCount] = useState(1)
  const [loading, setLoading] = useState(true)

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
        <h1>中英瑞食材词典</h1>
        <p>直接查询食材表、别名表、超市标签和孕期备注。</p>
      </div>
      <div className="panel">
        <div className="search-row">
          <input placeholder="搜索中文 / English / svenska" value={query} onChange={(e) => setQuery(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && run(0)} />
          <button className="primary" onClick={() => run(0)}>查询</button>
        </div>
        <p style={{ fontSize: 13, color: 'var(--muted)' }}>共 {total.toLocaleString()} 条</p>
        {loading && <p style={{ color: 'var(--muted)' }}>加载中…</p>}
        {!loading && items.length === 0 && <p style={{ color: 'var(--muted)' }}>没有匹配的食材，换个关键词试试。</p>}
        {!loading && items.map((item) => (
          <div className="recipe-row" key={item.id} style={{ cursor: 'default' }}>
            <div>
              <div className="title">{item.chinese_simplified}</div>
              <div className="meta">{item.english} · {item.swedish} · 超市标签：{item.supermarket_label_sv}</div>
            </div>
            <span className="badge">{item.category}</span>
          </div>
        ))}
        <div className="pagination">
          <button disabled={page <= 0} onClick={() => run(page - 1)}>‹ 上一页</button>
          <span style={{ fontSize: 13 }}>第 {page + 1} / {pageCount} 页</span>
          <button disabled={page >= pageCount - 1} onClick={() => run(page + 1)}>下一页 ›</button>
        </div>
      </div>
    </div>
  )
}
