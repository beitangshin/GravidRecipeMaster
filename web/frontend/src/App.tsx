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
import AccountMenu from './components/AccountMenu'
import { useLanguage } from './i18n/LanguageContext'
import { LANGS, type Lang } from './i18n/translations'
import './App.css'

export default function App() {
  const { lang, setLang, t } = useLanguage()

  const NAV_ITEMS = [
    { to: '/', label: t('nav.home'), end: true },
    { to: '/recipes', label: t('nav.recipes') },
    { to: '/assistant', label: t('nav.assistant') },
    { to: '/planner', label: t('nav.planner') },
    { to: '/shopping', label: t('nav.shopping') },
    { to: '/dictionary', label: t('nav.dictionary') },
    { to: '/review', label: t('nav.review') },
    { to: '/help', label: t('nav.help') },
  ]

  return (
    <div className="shell">
      <header className="top-bar">
        <div className="brand">
          <div className="logo">G</div>
          <div>
            <div className="brand-title">{t('brand.title')}</div>
            <div className="brand-subtitle">{t('brand.subtitle')}</div>
          </div>
        </div>
        <nav className="nav-row">
          {NAV_ITEMS.map((item) => (
            <NavLink key={item.to} to={item.to} end={item.end} className={({ isActive }) => (isActive ? 'nav-link active' : 'nav-link')}>
              {item.label}
            </NavLink>
          ))}
        </nav>
        <select
          className="lang-select"
          value={lang}
          onChange={(e) => setLang(e.target.value as Lang)}
          aria-label="Language"
        >
          {LANGS.map((l) => (
            <option key={l.value} value={l.value}>
              {l.label}
            </option>
          ))}
        </select>
        <AccountMenu />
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
                <h1>{t('notfound.title')}</h1>
                <p>
                  {t('notfound.body')} <Link to="/">{t('notfound.back')}</Link>
                </p>
              </div>
            }
          />
        </Routes>
      </main>
    </div>
  )
}
