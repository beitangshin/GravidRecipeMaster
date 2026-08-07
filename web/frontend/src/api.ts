// In local dev this stays empty and Vite's proxy (vite.config.ts) forwards
// /api/* to the backend on :8000. In production the frontend is deployed as
// a separate static site with its own origin, so it needs the backend's
// real URL baked in at build time via VITE_API_BASE_URL (Vite only exposes
// env vars prefixed with VITE_, and only at build time, not runtime).
const BASE = import.meta.env.VITE_API_BASE_URL || ''

// Thrown by request() for any 401 - endpoints that write personal data
// (favorites, planner, shopping list, assistant chat) require a logged-in
// account so logged-out use never creates orphaned data with no way back
// to an account. Callers catch this to show a "please log in" prompt.
export class AuthRequiredError extends Error {}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const response = await fetch(`${BASE}${path}`, {
    credentials: 'include',
    headers: { 'Content-Type': 'application/json' },
    ...init,
  })
  if (response.status === 401) throw new AuthRequiredError()
  return response.json() as Promise<T>
}

export type Recipe = {
  id: number
  title_sv?: string | null
  title_zh?: string | null
  title_en?: string | null
  canonical_url?: string
  image_url?: string | null
  total_minutes?: number | null
  pregnancy_status?: string
  safety_confidence?: string
  overall_score?: number | null
  protein_score?: number | null
  iron_score?: number | null
  fiber_score?: number | null
  source?: string
}

export type SearchResult = {
  ok: boolean
  items: Recipe[]
  total: number
  page: number
  page_count: number
  summary: string
}

export const api = {
  searchRecipes: (q: string, page = 0, pageSize = 8) =>
    request<SearchResult>(`/api/recipes/search?q=${encodeURIComponent(q)}&page=${page}&page_size=${pageSize}`),

  dictionary: (q: string, page = 0, pageSize = 8) =>
    request<SearchResult>(`/api/recipes/dictionary?q=${encodeURIComponent(q)}&page=${page}&page_size=${pageSize}`),

  reviewQueue: (q: string, page = 0, pageSize = 8) =>
    request<SearchResult>(`/api/recipes/review-queue?q=${encodeURIComponent(q)}&page=${page}&page_size=${pageSize}`),

  dailyFeatured: (count = 8) =>
    request<{ ok: boolean; items: Recipe[] }>(`/api/recipes/daily-featured?count=${count}`),

  recipeDetails: (id: number) =>
    request<{ ok: boolean; recipe?: any; ingredients?: any[]; steps?: any[]; error?: string }>(`/api/recipes/${id}`),

  week: (weekStart?: string) =>
    request<{ ok: boolean; plan: any; items: any[] }>(`/api/planner/week${weekStart ? `?week_start=${weekStart}` : ''}`),

  setMeal: (body: { week_start: string; meal_date: string; meal_slot: string; recipe_id: number; servings?: number }) =>
    request(`/api/planner/meal`, { method: 'POST', body: JSON.stringify(body) }),

  removeMeal: (body: { week_start: string; meal_date: string; meal_slot: string }) =>
    request(`/api/planner/meal`, { method: 'DELETE', body: JSON.stringify(body) }),

  clearWeek: (weekStart: string) =>
    request(`/api/planner/week/${weekStart}/clear`, { method: 'POST' }),

  shoppingList: (weekStart?: string) =>
    request<{ ok: boolean; items: any[] }>(`/api/planner/shopping-list${weekStart ? `?week_start=${weekStart}` : ''}`),

  generateShoppingList: (weekStart?: string) =>
    request<{ ok: boolean; items: any[] }>(`/api/planner/shopping-list/generate${weekStart ? `?week_start=${weekStart}` : ''}`, { method: 'POST' }),

  toggleShoppingItem: (itemId: number, checked: boolean) =>
    request(`/api/planner/shopping-list/${itemId}/toggle?checked=${checked}`, { method: 'POST' }),

  favorites: (page = 0, pageSize = 20) =>
    request<SearchResult>(`/api/planner/favorites?page=${page}&page_size=${pageSize}`),

  toggleFavorite: (recipeId: number) =>
    request<{ ok: boolean; favorite: boolean }>(`/api/planner/favorites/${recipeId}/toggle`, { method: 'POST' }),

  isFavorite: (recipeId: number) =>
    request<{ favorite: boolean }>(`/api/planner/favorites/${recipeId}`),

  favoritesStatus: (recipeIds: number[]) =>
    recipeIds.length === 0
      ? Promise.resolve({ favorite_ids: [] as number[] })
      : request<{ favorite_ids: number[] }>(`/api/planner/favorites-status?ids=${recipeIds.join(',')}`),

  searchHistory: () => request<{ queries: string[] }>(`/api/planner/search-history`),

  assistantStatus: () =>
    request<{ configured: boolean; database_available: boolean; guideline_library_available: boolean }>(`/api/assistant/status`),

  assistantHistory: () => request<{ messages: any[] }>(`/api/assistant/history`),

  ask: (message: string) =>
    request<{ ok: boolean; answer?: string; error?: string; recommended_recipe_ids?: number[] }>(`/api/assistant/ask`, {
      method: 'POST',
      body: JSON.stringify({ message }),
    }),

  /** Stream assistant thinking process + answer via SSE.
   *  `onEvent` is called for each event type: progress, thinking, tool_call,
   *  tool_result, answer, error. Returns when the stream ends. */
  askStreaming: async (
    message: string,
    onEvent: (event: Record<string, unknown>) => void,
    signal?: AbortSignal,
  ): Promise<void> => {
    const response = await fetch(`${BASE}/api/assistant/ask-stream`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ message }),
      credentials: 'include',
      signal,
    })
    if (response.status === 401) throw new AuthRequiredError()
    if (!response.ok) {
      let message = `请求失败（${response.status}）`
      try {
        const body = await response.json()
        message = body.detail || body.error || message
      } catch {
        // non-JSON error body, fall back to the generic message above
      }
      onEvent({ type: 'error', content: message })
      return
    }

    const reader = response.body!.getReader()
    const decoder = new TextDecoder()
    let buffer = ''

    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      buffer += decoder.decode(value, { stream: true })

      const lines = buffer.split('\n')
      buffer = lines.pop() || ''

      for (const line of lines) {
        if (line.startsWith('data: ')) {
          try {
            const event = JSON.parse(line.slice(6))
            onEvent(event)
          } catch {
            // skip malformed events
          }
        }
      }
    }
  },

  newConversation: () => request(`/api/assistant/new-conversation`, { method: 'POST' }),

  me: () => request<{ logged_in: boolean; username?: string }>(`/api/auth/me`),

  login: (username: string, password: string) =>
    request<{ ok: boolean; username?: string; error?: string }>(`/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ username, password }),
    }),

  logout: () => request<{ ok: boolean }>(`/api/auth/logout`, { method: 'POST' }),
}

export function recipeTitle(recipe: Recipe, lang: 'zh' | 'en' | 'sv' = 'zh'): string {
  if (lang === 'en') return recipe.title_en || recipe.title_zh || recipe.title_sv || 'Untitled recipe'
  if (lang === 'sv') return recipe.title_sv || recipe.title_en || recipe.title_zh || 'Namnlöst recept'
  return recipe.title_zh || recipe.title_en || recipe.title_sv || '未命名食谱'
}
