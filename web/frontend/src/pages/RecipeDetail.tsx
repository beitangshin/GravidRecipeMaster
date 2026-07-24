import { useEffect, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { api } from '../api'
import AddToPlanModal from '../components/AddToPlanModal'

export default function RecipeDetail() {
  const { id } = useParams()
  const recipeId = Number(id)
  const navigate = useNavigate()
  const [data, setData] = useState<any>(null)
  const [isFavorite, setIsFavorite] = useState(false)
  const [showAdd, setShowAdd] = useState(false)

  useEffect(() => {
    api.recipeDetails(recipeId).then(setData)
    api.isFavorite(recipeId).then((r) => setIsFavorite(r.favorite))
  }, [recipeId])

  if (!data) return <p>加载中…</p>
  if (!data.ok) return <p>{data.error || '菜谱暂时无法读取'}</p>

  const recipe = data.recipe
  const title = recipe.title_zh || recipe.title_sv || '未命名食谱'

  async function toggleFavorite() {
    const result = await api.toggleFavorite(recipeId)
    setIsFavorite(result.favorite)
  }

  return (
    <div>
      <div className="panel">
        <button onClick={() => navigate(-1)}>← 返回</button>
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
          {recipe.source} · {recipe.servings ? `${recipe.servings} 人份` : '份量待补齐'} · {recipe.total_minutes ? `${recipe.total_minutes} 分钟` : '时间未知'}
        </p>
        <p>
          {recipe.pregnancy_status === 'SAFE' ? '✓ 初筛通过' : '⚠ 调整后可用'} · {recipe.safety_confidence} 置信度
        </p>
        <div style={{ display: 'flex', gap: 10, margin: '14px 0' }}>
          {recipe.canonical_url && <a href={recipe.canonical_url} target="_blank" rel="noreferrer"><button>ICA 原页 ↗</button></a>}
          <button onClick={toggleFavorite}>{isFavorite ? '★ 已收藏' : '☆ 收藏'}</button>
          <button className="primary" onClick={() => setShowAdd(true)}>＋ 加入周食谱</button>
        </div>

        {recipe.description && <p>{recipe.description}</p>}

        {recipe.required_modifications?.length > 0 && (
          <div style={{ background: '#fff0e8', color: '#9b4632', padding: 12, borderRadius: 12, marginBottom: 14 }}>
            <b>孕期调整</b>
            <ul>{recipe.required_modifications.map((m: string, i: number) => <li key={i}>{m}</li>)}</ul>
          </div>
        )}

        <h3>配料</h3>
        <ul>
          {(data.ingredients || []).map((ing: any, i: number) => (
            <li key={i}>
              {ing.preparation_note && <b>{ing.preparation_note}: </b>}
              {ing.original_text}
              {ing.supermarket_label_sv && <span style={{ color: 'var(--muted)' }}> ({ing.supermarket_label_sv})</span>}
            </li>
          ))}
        </ul>

        <h3>做法</h3>
        {(data.steps || []).length === 0 ? (
          <p style={{ color: '#9b4632' }}>这道菜的原站步骤仍在断点抓取队列中；完成前不会伪造步骤。</p>
        ) : (
          <ol>{data.steps.map((s: any) => <li key={s.position}>{s.instruction}</li>)}</ol>
        )}

        <h3>评分</h3>
        <p>综合 {recipe.overall_score?.toFixed(1)} · 蛋白 {recipe.protein_score} · 铁 {recipe.iron_score} · 纤维 {recipe.fiber_score}</p>
      </div>

      {showAdd && <AddToPlanModal recipeId={recipeId} onClose={() => setShowAdd(false)} />}
    </div>
  )
}
