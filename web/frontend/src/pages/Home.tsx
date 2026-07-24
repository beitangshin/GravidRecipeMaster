import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { api, recipeTitle, type Recipe } from '../api'

export default function Home() {
  const [items, setItems] = useState<Recipe[]>([])
  const [index, setIndex] = useState(0)
  const navigate = useNavigate()

  useEffect(() => {
    api.dailyFeatured(8).then((result) => setItems(result.items || []))
  }, [])

  const featured = items[index]

  return (
    <div>
      <div className="page-header">
        <h1>今天也要好好吃饭</h1>
        <p>本地知识库 · 孕期安全初筛食谱推荐</p>
      </div>

      {featured && (
        <div className="panel">
          {featured.image_url && (
            <img
              src={featured.image_url}
              alt={recipeTitle(featured)}
              style={{ width: '100%', maxHeight: 260, objectFit: 'cover', borderRadius: 12, marginBottom: 12 }}
              onError={(e) => { (e.target as HTMLImageElement).style.display = 'none' }}
            />
          )}
          <div className="badge">今日随机精选 · {featured.total_minutes} 分钟</div>
          <h2 style={{ margin: '10px 0' }}>{recipeTitle(featured)}</h2>
          <p style={{ color: 'var(--muted)', fontSize: 13 }}>
            综合 {featured.overall_score?.toFixed(1)} · 蛋白 {featured.protein_score} · 铁 {featured.iron_score} · 纤维 {featured.fiber_score}
          </p>
          <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
            <button className="primary" onClick={() => navigate(`/recipes/${featured.id}`)}>查看本地菜谱 →</button>
            <button disabled={index === 0} onClick={() => setIndex((i) => Math.max(0, i - 1))}>‹</button>
            <span style={{ fontSize: 13 }}>{index + 1} / {items.length}</span>
            <button disabled={index >= items.length - 1} onClick={() => setIndex((i) => Math.min(items.length - 1, i + 1))}>›</button>
          </div>
        </div>
      )}

      <div className="metrics">
        <div className="metric green">
          <div className="value">23,426</div>
          <div className="label">本地知识库配方数</div>
        </div>
        <div className="metric gold">
          <div className="value">SAFE / SAFE_WITH_MOD</div>
          <div className="label">自动初筛通过分类</div>
        </div>
        <div className="metric blue">
          <div className="value">DeepSeek</div>
          <div className="label">AI 助手驱动模型</div>
        </div>
      </div>

      <div className="panel">
        <p>⚠ 自动初筛不是人工医学审核，食用前请核对原链接和最新官方建议。</p>
      </div>
    </div>
  )
}
