import { Link, NavLink, Route, Routes } from 'react-router-dom'
import Home from './pages/Home'
import Recipes from './pages/Recipes'
import RecipeDetail from './pages/RecipeDetail'
import Assistant from './pages/Assistant'
import Planner from './pages/Planner'
import Shopping from './pages/Shopping'
import Dictionary from './pages/Dictionary'
import Review from './pages/Review'
import Help from './pages/Help'
import './App.css'

const NAV_ITEMS = [
  { to: '/', label: '今日概览', end: true },
  { to: '/recipes', label: '食谱浏览' },
  { to: '/assistant', label: 'AI 助手' },
  { to: '/planner', label: '每周计划' },
  { to: '/shopping', label: '购物清单' },
  { to: '/dictionary', label: '食材词典' },
  { to: '/review', label: '审核队列' },
  { to: '/help', label: '帮助' },
]

export default function App() {
  return (
    <div className="shell">
      <header className="top-bar">
        <div className="brand">
          <div className="logo">G</div>
          <div>
            <div className="brand-title">孕味</div>
            <div className="brand-subtitle">GRAVID RECIPE</div>
          </div>
        </div>
        <nav className="nav-row">
          {NAV_ITEMS.map((item) => (
            <NavLink key={item.to} to={item.to} end={item.end} className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}>
              {item.label}
            </NavLink>
          ))}
        </nav>
      </header>
      <main className="main-content">
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/recipes" element={<Recipes />} />
          <Route path="/recipes/:id" element={<RecipeDetail />} />
          <Route path="/assistant" element={<Assistant />} />
          <Route path="/planner" element={<Planner />} />
          <Route path="/shopping" element={<Shopping />} />
          <Route path="/dictionary" element={<Dictionary />} />
          <Route path="/review" element={<Review />} />
          <Route path="/help" element={<Help />} />
          <Route
            path="*"
            element={
              <div className="panel">
                <h1>页面不存在</h1>
                <p>
                  找不到这个页面。<Link to="/">返回今日概览</Link>
                </p>
              </div>
            }
          />
        </Routes>
      </main>
    </div>
  )
}
