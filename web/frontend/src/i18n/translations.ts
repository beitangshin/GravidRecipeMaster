export type Lang = 'zh' | 'en' | 'sv'

export const LANGS: { value: Lang; label: string }[] = [
  { value: 'zh', label: '中文' },
  { value: 'en', label: 'English' },
  { value: 'sv', label: 'Svenska' },
]

type Dict = Record<string, Record<Lang, string>>

export const translations: Dict = {
  // Brand
  'brand.title': { zh: '孕味', en: 'Gravid Recipe', sv: 'Gravid Recept' },
  'brand.subtitle': { zh: 'GRAVID RECIPE', en: 'PREGNANCY-SAFE RECIPES', sv: 'GRAVIDITETSSÄKRA RECEPT' },

  // Nav
  'nav.home': { zh: '今日概览', en: 'Overview', sv: 'Dagens översikt' },
  'nav.recipes': { zh: '食谱浏览', en: 'Recipes', sv: 'Recept' },
  'nav.assistant': { zh: 'AI 助手', en: 'AI Assistant', sv: 'AI-assistent' },
  'nav.planner': { zh: '每周计划', en: 'Weekly Plan', sv: 'Veckoplan' },
  'nav.shopping': { zh: '购物清单', en: 'Shopping List', sv: 'Inköpslista' },
  'nav.dictionary': { zh: '食材词典', en: 'Ingredient Dictionary', sv: 'Ingrediensordbok' },
  'nav.review': { zh: '审核队列', en: 'Review Queue', sv: 'Granskningskö' },
  'nav.help': { zh: '帮助', en: 'Help', sv: 'Hjälp' },

  // 404
  'notfound.title': { zh: '页面不存在', en: 'Page not found', sv: 'Sidan finns inte' },
  'notfound.body': { zh: '找不到这个页面。', en: "This page couldn't be found.", sv: 'Den här sidan kunde inte hittas.' },
  'notfound.back': { zh: '返回今日概览', en: 'Back to overview', sv: 'Tillbaka till översikt' },

  // Home
  'home.title': { zh: '今天也要好好吃饭', en: "Let's eat well today", sv: 'Dags att äta gott idag' },
  'home.subtitle': { zh: '本地知识库 · 孕期安全初筛食谱推荐', en: 'Local knowledge base · Pregnancy-safe recipe screening', sv: 'Lokal databas · Graviditetssäkra receptförslag' },
  'home.featuredBadge': { zh: '今日随机精选', en: "Today's pick", sv: 'Dagens val' },
  'home.minutes': { zh: '分钟', en: 'min', sv: 'min' },
  'home.viewRecipe': { zh: '查看本地菜谱 →', en: 'View recipe →', sv: 'Visa recept →' },
  'home.scoreOverall': { zh: '综合', en: 'Overall', sv: 'Totalt' },
  'home.scoreProtein': { zh: '蛋白', en: 'Protein', sv: 'Protein' },
  'home.scoreIron': { zh: '铁', en: 'Iron', sv: 'Järn' },
  'home.scoreFiber': { zh: '纤维', en: 'Fiber', sv: 'Fiber' },
  'home.metricRecipes': { zh: '本地知识库配方数', en: 'Recipes in local database', sv: 'Recept i lokal databas' },
  'home.metricSafe': { zh: '自动初筛通过分类', en: 'Auto-screened categories', sv: 'Automatiskt granskade kategorier' },
  'home.metricAi': { zh: 'AI 助手驱动模型', en: 'AI assistant model', sv: 'AI-assistentens modell' },
  'home.disclaimer': { zh: '⚠ 自动初筛不是人工医学审核，食用前请核对原链接和最新官方建议。', en: '⚠ Automatic screening is not a medical review — check the original source and latest official guidance before eating.', sv: '⚠ Automatisk granskning är ingen medicinsk bedömning – kontrollera originalkällan och senaste officiella råd innan du äter.' },

  // Recipes page
  'recipes.title': { zh: '食谱浏览', en: 'Browse recipes', sv: 'Bläddra recept' },
  'recipes.subtitle': { zh: '可组合菜名、任意食材、中英瑞别名、营养目标、耗时、忌口和烹饪类型；结果来自 23,426 道真实菜谱。', en: 'Combine dish names, ingredients, aliases in any of the three languages, nutrition goals, cook time, dietary restrictions and cuisine type; results come from 23,426 real recipes.', sv: 'Kombinera rätter, ingredienser, alias på tre språk, näringsmål, tillagningstid, kostrestriktioner och typ av kök; resultaten kommer från 23 426 verkliga recept.' },
  'recipes.searchPlaceholder': { zh: '例如：30分钟内、高纤维、无乳糖、不要洋葱的鸡肉', en: 'e.g. under 30 min, high fiber, lactose-free chicken, no onion', sv: 't.ex. under 30 min, fiberrik, laktosfri kyckling, ingen lök' },
  'recipes.search': { zh: '搜索', en: 'Search', sv: 'Sök' },
  'recipes.myFavorites': { zh: '我的收藏', en: 'My favorites', sv: 'Mina favoriter' },
  'recipes.resultCount': { zh: '查询结果', en: 'Results', sv: 'Resultat' },
  'recipes.totalSummary': { zh: '共 {total} 条 · {summary}', en: '{total} total · {summary}', sv: '{total} totalt · {summary}' },
  'recipes.loading': { zh: '加载中…', en: 'Loading…', sv: 'Laddar…' },
  'recipes.noFavorites': { zh: '还没有收藏任何食谱，去食谱列表点 ☆ 试试。', en: "You haven't favorited any recipes yet — tap ☆ in the list to add one.", sv: 'Du har inte sparat några favoriter än – tryck på ☆ i listan.' },
  'recipes.noResults': { zh: '没有匹配的食谱，换个关键词试试。', en: 'No matching recipes — try different keywords.', sv: 'Inga matchande recept – prova andra sökord.' },
  'recipes.passed': { zh: '初筛通过', en: 'Screened OK', sv: 'Godkänd granskning' },
  'recipes.addToWeek': { zh: '＋ 加入本周', en: '＋ Add to week', sv: '＋ Lägg till vecka' },
  'recipes.prevPage': { zh: '‹ 上一页', en: '‹ Previous', sv: '‹ Föregående' },
  'recipes.nextPage': { zh: '下一页 ›', en: 'Next ›', sv: 'Nästa ›' },
  'recipes.pageOf': { zh: '第 {page} / {count} 页', en: 'Page {page} of {count}', sv: 'Sida {page} av {count}' },

  // Recipe detail
  'detail.back': { zh: '← 返回', en: '← Back', sv: '← Tillbaka' },
  'detail.servings': { zh: '{n} 人份', en: '{n} servings', sv: '{n} portioner' },
  'detail.servingsUnknown': { zh: '份量待补齐', en: 'Servings unknown', sv: 'Portioner okänt' },
  'detail.minutes': { zh: '{n} 分钟', en: '{n} min', sv: '{n} min' },
  'detail.timeUnknown': { zh: '时间未知', en: 'Time unknown', sv: 'Tid okänd' },
  'detail.safe': { zh: '✓ 初筛通过', en: '✓ Screened OK', sv: '✓ Godkänd granskning' },
  'detail.needsMod': { zh: '⚠ 调整后可用', en: '⚠ Usable with modification', sv: '⚠ Användbar med justering' },
  'detail.confidence': { zh: '置信度', en: 'confidence', sv: 'konfidens' },
  'detail.originalPage': { zh: 'ICA 原页 ↗', en: 'Original page ↗', sv: 'Originalsida ↗' },
  'detail.addToWeek': { zh: '＋ 加入周食谱', en: '＋ Add to weekly plan', sv: '＋ Lägg till veckoplan' },
  'detail.modifications': { zh: '孕期调整', en: 'Pregnancy modifications', sv: 'Justeringar för graviditet' },
  'detail.ingredients': { zh: '配料', en: 'Ingredients', sv: 'Ingredienser' },
  'detail.steps': { zh: '做法', en: 'Steps', sv: 'Instruktioner' },
  'detail.noSteps': { zh: '这道菜的原站步骤仍在断点抓取队列中；完成前不会伪造步骤。', en: "This recipe's original steps are still queued for crawling; we won't fabricate steps until they're available.", sv: 'De ursprungliga stegen för detta recept väntar fortfarande på hämtning; vi hittar inte på steg innan de finns tillgängliga.' },
  'detail.scores': { zh: '评分', en: 'Scores', sv: 'Poäng' },
  'detail.notFound': { zh: '菜谱暂时无法读取', en: 'Recipe could not be loaded', sv: 'Receptet kunde inte laddas' },

  // Favorite button
  'fav.saved': { zh: '★ 已收藏', en: '★ Saved', sv: '★ Sparad' },
  'fav.save': { zh: '☆ 收藏', en: '☆ Save', sv: '☆ Spara' },

  // Assistant
  'assistant.badge': { zh: 'DEEPSEEK + LOCAL KNOWLEDGE', en: 'DEEPSEEK + LOCAL KNOWLEDGE', sv: 'DEEPSEEK + LOKAL KUNSKAP' },
  'assistant.title': { zh: 'AI 菜谱助手', en: 'AI Recipe Assistant', sv: 'AI-receptassistent' },
  'assistant.subtitle': { zh: '菜谱与指南证据均在服务器端查询本地数据库；DeepSeek Key 和提示词模板从不下发到浏览器。', en: 'Recipe and guideline evidence is looked up server-side against the local database; the DeepSeek key and prompt templates never reach the browser.', sv: 'Recept- och riktlinjebevis slås upp server-side mot den lokala databasen; DeepSeek-nyckeln och promptmallarna når aldrig webbläsaren.' },
  'assistant.configured': { zh: 'DeepSeek 已配置', en: 'DeepSeek configured', sv: 'DeepSeek konfigurerad' },
  'assistant.notConfigured': { zh: '未配置 API Key', en: 'API key not configured', sv: 'API-nyckel ej konfigurerad' },
  'assistant.dbOk': { zh: '数据库正常', en: 'Database OK', sv: 'Databas OK' },
  'assistant.dbUnavailable': { zh: '数据库不可用', en: 'Database unavailable', sv: 'Databas otillgänglig' },
  'assistant.newConversation': { zh: '↺ 新会话', en: '↺ New conversation', sv: '↺ Ny konversation' },
  'assistant.disclaimer': { zh: '提示：本地优先，只把命中的菜谱或指南片段发给 DeepSeek；资料不足、过期或明确要求最新时才联网。未读取来源时禁止声称已核实。', en: 'Note: local-first — only matched recipe or guideline snippets are sent to DeepSeek; the web is only used when local data is insufficient, outdated, or the latest info is explicitly requested. It must never claim to have verified a source it did not read.', sv: 'Obs: lokalt först – endast matchande recept- eller riktlinjeutdrag skickas till DeepSeek; webben används bara när lokal data saknas, är föråldrad eller senaste info uttryckligen efterfrågas. Den får aldrig påstå sig ha verifierat en källa den inte läst.' },
  'assistant.emptyHint': { zh: '可以直接问："我想吃 30 分钟内、补铁又不容易便秘的牛肉菜" 或 "帮我生成一周晚餐计划并保存"。', en: 'Try asking: "I want a beef dish under 30 minutes that\'s iron-rich and won\'t cause constipation" or "Generate and save a weekly dinner plan for me".', sv: 'Prova att fråga: "Jag vill ha en nötköttsrätt under 30 minuter som är järnrik och inte ger förstoppning" eller "Skapa och spara en veckomeny för middagar".' },
  'assistant.viewRecipe': { zh: '查看', en: 'View', sv: 'Visa' },
  'assistant.error': { zh: '错误：{msg}', en: 'Error: {msg}', sv: 'Fel: {msg}' },
  'assistant.placeholder': { zh: '描述口味、食材、忌口、时间和营养目标…', en: 'Describe taste, ingredients, restrictions, time and nutrition goals…', sv: 'Beskriv smak, ingredienser, restriktioner, tid och näringsmål…' },
  'assistant.sending': { zh: '查询中…', en: 'Asking…', sv: 'Frågar…' },
  'assistant.send': { zh: '发送', en: 'Send', sv: 'Skicka' },

  // Planner
  'planner.title': { zh: '我的周食谱', en: 'My weekly plan', sv: 'Min veckoplan' },
  'planner.subtitle': { zh: '{start} ~ {end} · 已安排 {n} / 21 餐', en: '{start} – {end} · {n} / 21 meals planned', sv: '{start} – {end} · {n} / 21 måltider planerade' },
  'planner.generateShopping': { zh: '一键生成购物清单', en: 'Generate shopping list', sv: 'Skapa inköpslista' },
  'planner.clearWeek': { zh: '清空本周', en: 'Clear week', sv: 'Rensa vecka' },
  'planner.generating': { zh: '生成中…', en: 'Generating…', sv: 'Skapar…' },
  'planner.generateOk': { zh: '购物清单已生成，前往「购物清单」页面查看', en: 'Shopping list generated — check the Shopping List page', sv: 'Inköpslistan har skapats – se sidan Inköpslista' },
  'planner.generateFail': { zh: '生成失败', en: 'Generation failed', sv: 'Det gick inte att skapa listan' },
  'planner.remove': { zh: '移除', en: 'Remove', sv: 'Ta bort' },
  'planner.unplanned': { zh: '未安排（可在食谱浏览/AI 助手页面点击"加入本周"选择{day}{slot}）', en: 'Not planned (choose {day} {slot} via "Add to week" on Recipes/AI Assistant)', sv: 'Ej planerad (välj {day} {slot} via "Lägg till vecka" på Recept/AI-assistent)' },
  'planner.breakfast': { zh: '早餐', en: 'Breakfast', sv: 'Frukost' },
  'planner.lunch': { zh: '午餐', en: 'Lunch', sv: 'Lunch' },
  'planner.dinner': { zh: '晚餐', en: 'Dinner', sv: 'Middag' },
  'planner.mon': { zh: '周一', en: 'Mon', sv: 'Mån' },
  'planner.tue': { zh: '周二', en: 'Tue', sv: 'Tis' },
  'planner.wed': { zh: '周三', en: 'Wed', sv: 'Ons' },
  'planner.thu': { zh: '周四', en: 'Thu', sv: 'Tors' },
  'planner.fri': { zh: '周五', en: 'Fri', sv: 'Fre' },
  'planner.sat': { zh: '周六', en: 'Sat', sv: 'Lör' },
  'planner.sun': { zh: '周日', en: 'Sun', sv: 'Sön' },

  // Shopping
  'shopping.title': { zh: '购物清单', en: 'Shopping list', sv: 'Inköpslista' },
  'shopping.subtitle': { zh: '根据本周计划自动汇总配料；在「每周计划」页面点击"一键生成购物清单"刷新。', en: 'Ingredients are automatically aggregated from your weekly plan; refresh via "Generate shopping list" on the Weekly Plan page.', sv: 'Ingredienser samlas automatiskt från din veckoplan; uppdatera via "Skapa inköpslista" på sidan Veckoplan.' },
  'shopping.empty': { zh: '暂无购物清单，请先在「每周计划」页面生成。', en: 'No shopping list yet — generate one from the Weekly Plan page first.', sv: 'Ingen inköpslista än – skapa en från sidan Veckoplan först.' },

  // Dictionary
  'dictionary.title': { zh: '中英瑞食材词典', en: 'Ingredient Dictionary (中/EN/SV)', sv: 'Ingrediensordbok (中/EN/SV)' },
  'dictionary.subtitle': { zh: '直接查询食材表、别名表、超市标签和孕期备注。', en: 'Search ingredients, aliases, supermarket labels and pregnancy notes directly.', sv: 'Sök direkt bland ingredienser, alias, butiksetiketter och graviditetsanteckningar.' },
  'dictionary.searchPlaceholder': { zh: '搜索中文 / English / svenska', en: 'Search 中文 / English / svenska', sv: 'Sök 中文 / English / svenska' },
  'dictionary.search': { zh: '查询', en: 'Search', sv: 'Sök' },
  'dictionary.totalCount': { zh: '共 {total} 条', en: '{total} entries', sv: '{total} poster' },
  'dictionary.noResults': { zh: '没有匹配的食材，换个关键词试试。', en: 'No matching ingredients — try different keywords.', sv: 'Inga matchande ingredienser – prova andra sökord.' },
  'dictionary.supermarketLabel': { zh: '超市标签：{label}', en: 'Supermarket label: {label}', sv: 'Butiksetikett: {label}' },

  // Review queue
  'review.title': { zh: '未解决审核队列', en: 'Unresolved review queue', sv: 'Olösta granskningsärenden' },
  'review.subtitle': { zh: '直接读取 review_queue 表中的真实未解决条目和原因。', en: 'Reads real unresolved entries and reasons directly from the review_queue table.', sv: 'Läser verkliga olösta poster och orsaker direkt från review_queue-tabellen.' },
  'review.searchPlaceholder': { zh: '按标题或审核原因查询', en: 'Search by title or review reason', sv: 'Sök på titel eller granskningsorsak' },
  'review.search': { zh: '查询', en: 'Search', sv: 'Sök' },
  'review.totalCount': { zh: '共 {total} 条', en: '{total} entries', sv: '{total} poster' },
  'review.noResults': { zh: '没有匹配的审核条目。', en: 'No matching review entries.', sv: 'Inga matchande granskningsposter.' },
  'review.priority': { zh: '优先级 {n}', en: 'priority {n}', sv: 'prioritet {n}' },

  // Help
  'help.title': { zh: '帮助与常见问题', en: 'Help & FAQ', sv: 'Hjälp och vanliga frågor' },
  'help.subtitle': { zh: '怎么用这个网站，以及一些提示语是什么意思', en: 'How to use this site, and what certain messages mean', sv: 'Hur du använder sajten, och vad vissa meddelanden betyder' },
  'help.homeTitle': { zh: '今日概览', en: 'Overview', sv: 'Dagens översikt' },
  'help.homeBody': { zh: '每天随机展示一道本地知识库里的孕期安全菜谱，点击可查看完整配料和做法。', en: 'Shows a random pregnancy-safe recipe from the local database each day; click to see full ingredients and steps.', sv: 'Visar ett slumpmässigt graviditetssäkert recept från den lokala databasen varje dag; klicka för fullständiga ingredienser och instruktioner.' },
  'help.recipesTitle': { zh: '食谱浏览', en: 'Browse recipes', sv: 'Bläddra recept' },
  'help.recipesBody': { zh: '支持中英瑞混合搜索：菜名、食材、营养目标（如"高纤维"）、时间限制、忌口（如"无乳糖"）等都可以组合查询。点击"☆ 我的收藏"可以只看你收藏过的菜谱，收藏的菜也能直接加入本周计划。', en: 'Supports mixed Chinese/English/Swedish search: combine dish names, ingredients, nutrition goals (e.g. "high fiber"), time limits, dietary restrictions (e.g. "lactose-free") and more. Tap "☆ My favorites" to see only recipes you\'ve saved; favorites can be added directly to your weekly plan.', sv: 'Stödjer blandad sökning på kinesiska/engelska/svenska: kombinera rätter, ingredienser, näringsmål (t.ex. "fiberrik"), tidsgränser, kostrestriktioner (t.ex. "laktosfri") med mera. Tryck på "☆ Mina favoriter" för att bara se sparade recept; favoriter kan läggas till direkt i veckoplanen.' },
  'help.assistantTitle': { zh: 'AI 助手', en: 'AI Assistant', sv: 'AI-assistent' },
  'help.assistantBody': { zh: '基于 DeepSeek，只会推荐本地数据库里真实存在的菜谱，并且只有当轮工具真实返回过的菜谱才会出现"查看/加入本周/收藏"按钮。可以直接说"帮我生成一周晚餐计划并保存"，AI 会自动挑选菜谱并写入你的每周计划。', en: 'Powered by DeepSeek — only recommends recipes that really exist in the local database, and "View/Add to week/Save" buttons only appear for recipes actually returned by a tool call that turn. You can say "Generate and save a weekly dinner plan for me" and the AI will pick recipes and write them into your weekly plan.', sv: 'Drivs av DeepSeek – rekommenderar bara recept som verkligen finns i den lokala databasen, och knapparna "Visa/Lägg till vecka/Spara" visas bara för recept som faktiskt returnerats av ett verktygsanrop den omgången. Du kan säga "Skapa och spara en veckomeny för middagar" så väljer AI:n recept och skriver in dem i din veckoplan.' },
  'help.plannerTitle': { zh: '每周计划 / 购物清单', en: 'Weekly Plan / Shopping List', sv: 'Veckoplan / Inköpslista' },
  'help.plannerBody': { zh: '每周计划里可以查看/移除已安排的三餐；点"一键生成购物清单"会按食材部门自动汇总本周所有菜谱需要的食材。', en: 'View or remove planned meals in the Weekly Plan; tap "Generate shopping list" to automatically aggregate all ingredients needed this week, grouped by department.', sv: 'Visa eller ta bort planerade måltider i veckoplanen; tryck på "Skapa inköpslista" för att automatiskt samla alla ingredienser som behövs denna vecka, grupperade per avdelning.' },
  'help.faqTitle': { zh: '常见问题', en: 'FAQ', sv: 'Vanliga frågor' },
  'help.faq1Title': { zh: '自动初筛不是人工医学审核', en: 'Automatic screening is not a medical review', sv: 'Automatisk granskning är ingen medicinsk bedömning' },
  'help.faq1Body': { zh: '数据库里的 SAFE/SAFE_WITH_MODIFICATION 状态是自动规则判断的结果，不代表医生已经审核过，食用前请核对官方最新建议。', en: 'The SAFE/SAFE_WITH_MODIFICATION status in the database comes from automated rule checks, not a doctor\'s review — check the latest official guidance before eating.', sv: 'Statusen SAFE/SAFE_WITH_MODIFICATION i databasen kommer från automatiska regelkontroller, inte en läkares bedömning – kontrollera senaste officiella råd innan du äter.' },
  'help.faq2Title': { zh: '未配置 DeepSeek API Key', en: 'DeepSeek API key not configured', sv: 'DeepSeek API-nyckel ej konfigurerad' },
  'help.faq2Body': { zh: '说明网站后台还没有配置 AI 密钥，请联系管理员。', en: 'This means the site backend has no AI key configured yet — contact the administrator.', sv: 'Det betyder att webbplatsens backend saknar en konfigurerad AI-nyckel – kontakta administratören.' },
  'help.faq3Title': { zh: '本地指南库不可用', en: 'Local guideline library unavailable', sv: 'Lokalt riktlinjebibliotek otillgängligt' },
  'help.faq3Body': { zh: '官方孕期营养指南数据库还没有生成，AI 只能依赖菜谱数据库回答。', en: 'The official pregnancy nutrition guideline database hasn\'t been built yet, so the AI can only answer using the recipe database.', sv: 'Den officiella databasen för graviditetsnäringsråd har inte byggts än, så AI:n kan bara svara med hjälp av receptdatabasen.' },

  // Account
  'account.loginRegister': { zh: '登录 / 注册', en: 'Log in / Sign up', sv: 'Logga in / Registrera' },
  'account.login': { zh: '登录', en: 'Log in', sv: 'Logga in' },
  'account.register': { zh: '注册', en: 'Sign up', sv: 'Registrera' },
  'account.logout': { zh: '退出登录', en: 'Log out', sv: 'Logga ut' },
  'account.username': { zh: '用户名', en: 'Username', sv: 'Användarnamn' },
  'account.password': { zh: '密码', en: 'Password', sv: 'Lösenord' },
  'account.genericError': { zh: '操作失败', en: 'Something went wrong', sv: 'Något gick fel' },
  'account.usernameTaken': { zh: '用户名已被使用', en: 'Username is already taken', sv: 'Användarnamnet är upptaget' },
  'account.badCredentials': { zh: '用户名或密码不正确', en: 'Incorrect username or password', sv: 'Fel användarnamn eller lösenord' },
  'account.missingFields': { zh: '用户名和密码不能为空', en: 'Username and password are required', sv: 'Användarnamn och lösenord krävs' },
  'account.usernameLength': { zh: '用户名长度需在3-32个字符之间', en: 'Username must be 3-32 characters', sv: 'Användarnamnet måste vara 3-32 tecken' },
  'account.passwordLength': { zh: '密码至少需要6个字符', en: 'Password must be at least 6 characters', sv: 'Lösenordet måste vara minst 6 tecken' },
  'account.networkError': { zh: '网络错误，请稍后重试', en: 'Network error - please try again', sv: 'Nätverksfel – försök igen' },
  'account.submitting': { zh: '提交中…', en: 'Submitting…', sv: 'Skickar…' },
  'account.loginRequired': { zh: '这个功能需要先登录账号（右上角"登录/注册"）。', en: 'This feature requires logging in first (top-right "Log in / Sign up").', sv: 'Den här funktionen kräver inloggning (uppe till höger, "Logga in / Registrera").' },

  // AddToPlanModal
  'modal.addToWeek': { zh: '加入本周计划', en: 'Add to weekly plan', sv: 'Lägg till i veckoplan' },
  'modal.cancel': { zh: '取消', en: 'Cancel', sv: 'Avbryt' },
  'modal.confirm': { zh: '确认加入', en: 'Confirm', sv: 'Bekräfta' },
  'modal.saving': { zh: '保存中…', en: 'Saving…', sv: 'Sparar…' },
  'modal.saved': { zh: '已加入本周计划！', en: 'Added to weekly plan!', sv: 'Tillagd i veckoplanen!' },
  'modal.saveFailed': { zh: '保存失败', en: 'Save failed', sv: 'Det gick inte att spara' },
}

export function translate(lang: Lang, key: string, vars?: Record<string, string | number>): string {
  const entry = translations[key]
  let text = entry ? entry[lang] || entry.zh : key
  if (vars) {
    for (const [k, v] of Object.entries(vars)) {
      text = text.replace(`{${k}}`, String(v))
    }
  }
  return text
}
