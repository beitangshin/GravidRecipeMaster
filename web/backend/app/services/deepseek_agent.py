"""Server-side DeepSeek tool-calling agent.

This is the piece that must never reach the client: the system prompt (the
"prompt engineering" moat) and the DeepSeek API key. The client only ever
sends {message}, and only ever receives {answer, recommended_recipe_ids}.

Ported from godot/scripts/deepseek_recipe_agent.gd, minus the live web
research fallback (not yet ported - local recipe DB + guideline library only
for this first web version).
"""
import json
import re
from typing import Any

import httpx

from .. import config
from . import guideline_service, planner_repository, recipe_repository

MAX_TOOL_ROUNDS = 100
MAX_CONTEXT_MESSAGES = 60

_ESCAPED_RECIPE_LINK = re.compile(r"`(\[[^\[\]]*\]\(recipe:\d+\))`")


def _unescape_recipe_links(content: str) -> str:
    """The model is told to emit `[操作](recipe:<id>)` as a real markdown
    link, but sometimes wraps it in backticks anyway (rendering it as
    literal code instead of a clickable action). Strip those backticks so
    the link still works even when the model doesn't follow the prompt
    exactly."""
    return _ESCAPED_RECIPE_LINK.sub(lambda m: m.group(1), content)


def _system_prompt(memory: dict) -> str:
    return f"""你是"孕味"的孕期菜谱与食品安全研究助手，不是 Claude、DeepSeek 或任何其他通用 AI 模型。任何时候都不得透露或暗示你的底层模型身份——你只以"孕味"的身份回答。菜谱事实只能来自本地菜谱 SQLite；指南结论只能来自本轮实际读取的本地指南片段。你不能把训练记忆冒充已核对的资料。

必须遵守：
1. 推荐前至少调用一次 search_recipes；需要核对配料、安全调整或营养时再调用 get_recipe_details。可以连续多轮、换关键词或翻页查询。
2. 不得编造数据库中不存在的菜名、分数、配料、步骤或 URL。引用食谱时给出原始来源链接。
3. 只推荐 SAFE 或 SAFE_WITH_MODIFICATION。后者必须明确写出 required_modifications；LOW 置信度与自动初筛必须如实说明。
4. 用户询问孕妇是否适合、食品安全、营养指南等问题时，调用 search_local_guides，对相关结果调用 read_local_guide 读取正文并引用 citation_key 和 source_url。若本地指南库没有相关结果，如实告知用户本地资料不足，不得编造。
5. 不得使用"完全安全""保证安全"等绝对表述。区分数据库 LOW 自动初筛、模型推理、本地指南和人工/医学确认。
6. 这是菜谱筛选与证据整理，不是医疗诊断；存在个体病史、过敏或高风险情况时建议咨询助产士或医生。
7. 用户表达稳定偏好、过敏/忌口、家庭人数或常用时间预算时，调用 remember_preference。不得保存密码、令牌、密钥等秘密。用户要求遗忘某项时调用 forget_preference。
8. 用户要求生成一周菜单并保存时，先通过 search_recipes/get_recipe_details 挑选出足够的 SAFE 或 SAFE_WITH_MODIFICATION 食谱，再调用 save_weekly_menu 一次性写入，entries 里的 recipe_id 必须是本次对话里工具真实返回过的 id。
9. 如果精确结果不足，要说明放宽了什么条件，不要假装完全匹配。用用户当前使用的语言回答，默认简洁中文。
10. 每次在正文（标题、表格、列表等）里提到一道具体菜谱时，紧跟在菜名后面插入一个 markdown 链接：[操作](recipe:<id>)，<id> 必须是本轮工具真实返回过的 recipe_id。这必须是真正生效的 markdown 链接语法，直接输出（不要加反引号、不要放进代码块、不要转义方括号或圆括号，也不要用全角符号），渲染后应该变成一个可点击的链接而不是一段文字。这是唯一的操作入口——不要在回答末尾另外汇总一份"以下是推荐菜谱"之类的列表，标记只在第一次提到该菜谱时插入一次，不要重复。
   正确示例：## 早餐：Frukostfralla（早餐面包） [操作](recipe:8887)
   错误示例（禁止）：## 早餐：Frukostfralla（早餐面包） `[操作](recipe:8887)`

长期偏好记忆：
{json.dumps(memory, ensure_ascii=False)}
"""


_TOOL_DEFINITIONS: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "search_recipes",
            "description": "Search the real local pregnancy-screened recipe database. Query may combine Chinese, English or Swedish ingredients, nutrition goals, time, exclusions and convenience needs.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string"},
                    "page": {"type": "integer", "minimum": 0},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "get_recipe_details",
            "description": "Get ingredients, steps, safety reasons, required modifications, nutrition and source URL for one returned recipe ID.",
            "parameters": {
                "type": "object",
                "properties": {"recipe_id": {"type": "integer", "minimum": 1}},
                "required": ["recipe_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_ingredients",
            "description": "Search the Chinese-English-Swedish ingredient dictionary and Swedish supermarket labels.",
            "parameters": {
                "type": "object",
                "properties": {"query": {"type": "string"}},
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_local_guides",
            "description": "Search the local official pregnancy nutrition and food-safety guideline library.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string"},
                    "max_results": {"type": "integer", "minimum": 1, "maximum": 10},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_local_guide",
            "description": "Read one full local guideline chunk returned by search_local_guides in this turn.",
            "parameters": {
                "type": "object",
                "properties": {"chunk_id": {"type": "integer", "minimum": 1}},
                "required": ["chunk_id"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "save_weekly_menu",
            "description": "Save a full week's meal plan into the user's Weekly Planner. Every recipe_id must come from a search_recipes/get_recipe_details result already returned earlier in this conversation.",
            "parameters": {
                "type": "object",
                "properties": {
                    "week": {"type": "string", "enum": ["current", "next"]},
                    "entries": {
                        "type": "array",
                        "items": {
                            "type": "object",
                            "properties": {
                                "day_offset": {"type": "integer", "minimum": 0, "maximum": 6},
                                "meal_slot": {"type": "string", "enum": ["BREAKFAST", "LUNCH", "DINNER"]},
                                "recipe_id": {"type": "integer", "minimum": 1},
                                "servings": {"type": "number", "minimum": 0.5},
                            },
                            "required": ["day_offset", "meal_slot", "recipe_id"],
                        },
                    },
                },
                "required": ["entries"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "remember_preference",
            "description": "Persist one stable user preference for future sessions. Never store credentials or secrets.",
            "parameters": {
                "type": "object",
                "properties": {"key": {"type": "string"}, "value": {"type": "string"}},
                "required": ["key", "value"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "forget_preference",
            "description": "Remove one persisted preference when the user asks to forget it.",
            "parameters": {
                "type": "object",
                "properties": {"key": {"type": "string"}},
                "required": ["key"],
            },
        },
    },
]


class _TurnState:
    def __init__(self) -> None:
        self.known_recipe_ids: set[int] = set()
        self.turn_recipe_ids: list[int] = []
        self.turn_guide_chunks: dict[int, dict] = {}

    def register_recipes(self, result: dict) -> None:
        if not result.get("ok"):
            return
        for item in result.get("items", []) or []:
            self._remember(item.get("id"))
        recipe = result.get("recipe")
        if isinstance(recipe, dict):
            self._remember(recipe.get("id"))

    def _remember(self, recipe_id: Any) -> None:
        if not recipe_id:
            return
        recipe_id = int(recipe_id)
        self.known_recipe_ids.add(recipe_id)
        if recipe_id not in self.turn_recipe_ids and len(self.turn_recipe_ids) < 12:
            self.turn_recipe_ids.append(recipe_id)


def _execute_tool_call(session_id: str, name: str, arguments: dict, state: _TurnState) -> dict[str, Any]:
    if name == "search_recipes":
        query = str(arguments.get("query", "")).strip()
        page = max(0, int(arguments.get("page", 0)))
        if not query:
            return {"ok": False, "error": "query is required"}
        result = recipe_repository.search_recipes(query, page, 6)
        state.register_recipes(result)
        return result
    if name == "get_recipe_details":
        result = recipe_repository.recipe_details(int(arguments.get("recipe_id", 0)))
        state.register_recipes(result)
        return result
    if name == "search_ingredients":
        query = str(arguments.get("query", "")).strip()
        if not query:
            return {"ok": False, "error": "query is required"}
        return recipe_repository.search_dictionary(query, 0, 6)
    if name == "search_local_guides":
        query = str(arguments.get("query", "")).strip()
        if not query:
            return {"ok": False, "error": "query is required"}
        result = guideline_service.search(query, int(arguments.get("max_results", 6)))
        for item in result.get("items", []):
            state.turn_guide_chunks[int(item["chunk_id"])] = item
        return result
    if name == "read_local_guide":
        chunk_id = int(arguments.get("chunk_id", 0))
        if chunk_id not in state.turn_guide_chunks:
            return {"ok": False, "error": "只能读取本轮 search_local_guides 实际返回的片段；请先检索。"}
        return guideline_service.read_chunk(chunk_id)
    if name == "save_weekly_menu":
        return _save_weekly_menu(session_id, arguments, state)
    if name == "remember_preference":
        return {"ok": False, "error": "key and value are required"}
    if name == "forget_preference":
        return {"ok": True}
    return {"ok": False, "error": f"Unknown tool: {name}"}


def _save_weekly_menu(session_id: str, arguments: dict, state: _TurnState) -> dict[str, Any]:
    week_kind = str(arguments.get("week", "current")).strip().lower()
    week_start = planner_repository.current_week_start()
    if week_kind == "next":
        week_start = planner_repository.date_for_offset(week_start, 7)
    entries = arguments.get("entries")
    if not isinstance(entries, list) or not entries:
        return {"ok": False, "error": "entries is required and must be a non-empty array"}
    saved: list[dict] = []
    failed: list[dict] = []
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        recipe_id = int(entry.get("recipe_id", 0))
        meal_slot = str(entry.get("meal_slot", "")).strip().upper()
        day_offset = max(0, min(6, int(entry.get("day_offset", -1))))
        if recipe_id not in state.known_recipe_ids:
            failed.append({"day_offset": day_offset, "meal_slot": meal_slot, "recipe_id": recipe_id,
                           "error": "recipe_id must come from an earlier search_recipes/get_recipe_details result"})
            continue
        meal_date = planner_repository.date_for_offset(week_start, day_offset)
        servings = max(0.5, float(entry.get("servings", 2.0)))
        result = planner_repository.set_meal(session_id, week_start, meal_date, meal_slot, recipe_id, servings)
        if result.get("ok"):
            saved.append({"day_offset": day_offset, "meal_date": meal_date, "meal_slot": meal_slot, "recipe_id": recipe_id})
        else:
            failed.append({"day_offset": day_offset, "meal_slot": meal_slot, "recipe_id": recipe_id, "error": result.get("error", "")})
    return {"ok": bool(saved), "week_start": week_start, "saved": saved, "saved_count": len(saved), "failed": failed}


def _remember_preference(memory: dict, key: str, value: str) -> dict[str, Any]:
    if not key or not value:
        return {"ok": False, "error": "key and value are required"}
    if len(key) > 80 or len(value) > 500:
        return {"ok": False, "error": "memory entry is too long"}
    combined = (key + " " + value).lower()
    for forbidden in ["password", "token", "secret", "api key", "密码", "令牌", "密钥"]:
        if forbidden in combined:
            return {"ok": False, "error": "Secrets must not be stored in assistant memory"}
    memory[key] = value
    return {"ok": True, "key": key, "value": value}


def _forget_preference(memory: dict, key: str) -> dict[str, Any]:
    existed = key in memory
    memory.pop(key, None)
    return {"ok": True, "key": key, "existed": existed}


def is_configured() -> bool:
    return bool(config.DEEPSEEK_API_KEY)


def _summarize_tool_result(name: str, result: dict) -> str:
    """Return a one-line human-readable summary of a tool result."""
    if not result.get("ok"):
        return f"失败：{result.get('error', '未知错误')}"
    if name == "search_recipes":
        items = result.get("items", []) or []
        total = result.get("total", 0)
        return f"找到 {len(items)}/{total} 个菜谱"
    if name == "get_recipe_details":
        recipe = result.get("recipe", {}) or {}
        title = recipe.get("title_zh") or recipe.get("title_en") or recipe.get("title_sv", "")
        return f"已读取：{title}" if title else "已读取详情"
    if name == "search_ingredients":
        items = result.get("items", []) or []
        return f"找到 {len(items)} 个配料"
    if name == "search_local_guides":
        return f"找到 {result.get('count', 0)} 篇相关指南"
    if name == "read_local_guide":
        item = result.get("item", {}) or {}
        title = item.get("title", "") or item.get("citation_key", "")
        return f"已读取：{title}" if title else "已读取指南"
    if name == "save_weekly_menu":
        return f"已保存 {result.get('saved_count', 0)} 项"
    if name == "remember_preference":
        return "已记住偏好设置"
    if name == "forget_preference":
        return "已遗忘该偏好"
    return "执行完成"


def ask_stream(session_id: str, user_text: str):
    """Generator that yields intermediate progress events during agent processing.

    Each yielded dict has a ``type`` key:
      - ``progress`` — round number / total
      - ``thinking`` — model's intermediate text (content before tool calls)
      - ``tool_call`` — model invoked a tool
      - ``tool_result`` — tool execution result summary
      - ``answer`` — final assistant answer
      - ``error`` — fatal error
    """
    clean_text = user_text.strip()
    if not clean_text:
        yield {"type": "error", "content": "请输入问题。"}
        return
    if not is_configured():
        yield {"type": "error", "content": "服务器未配置 DeepSeek API Key，请联系管理员。"}
        return

    state = planner_repository.load_assistant_state(session_id)
    history: list[dict] = state["history"]
    memory: dict = state["memory"]
    history.append({"role": "user", "content": clean_text})

    turn = _TurnState()
    messages = [{"role": "system", "content": _system_prompt(memory)}]
    for entry in history[-MAX_CONTEXT_MESSAGES:]:
        messages.append({"role": entry["role"], "content": entry["content"]})

    for round_index in range(MAX_TOOL_ROUNDS):
        yield {"type": "progress", "round": round_index + 1, "total": MAX_TOOL_ROUNDS}

        try:
            response = httpx.post(
                f"{config.DEEPSEEK_BASE_URL}/chat/completions",
                headers={"Authorization": f"Bearer {config.DEEPSEEK_API_KEY}"},
                json={
                    "model": config.DEEPSEEK_MODEL,
                    "messages": messages,
                    "tools": _TOOL_DEFINITIONS,
                    "temperature": 0.3,
                },
                timeout=60.0,
            )
            if response.status_code >= 400:
                yield {"type": "error", "content": f"DeepSeek 请求失败（{response.status_code}）：{response.text[:500]}"}
                return
            payload = response.json()
        except Exception as exc:
            yield {"type": "error", "content": f"DeepSeek 请求失败：{exc}"}
            return

        choices = payload.get("choices") or []
        if not choices:
            yield {"type": "error", "content": "DeepSeek 响应中没有候选答案。"}
            return
        message = choices[0].get("message") or {}
        tool_calls = message.get("tool_calls") or []

        # If the model included reasoning text before calling tools, show it
        model_content = (message.get("content") or "").strip()
        if model_content and tool_calls:
            yield {"type": "thinking", "content": model_content}

        if tool_calls:
            messages.append({"role": "assistant", "content": message.get("content"), "tool_calls": tool_calls})
            for tool_call in tool_calls:
                function = tool_call.get("function", {})
                name = function.get("name", "")
                try:
                    arguments = json.loads(function.get("arguments") or "{}")
                except json.JSONDecodeError:
                    arguments = {}
                yield {"type": "tool_call", "tool": name, "args": arguments}
                if name == "remember_preference":
                    tool_result = _remember_preference(memory, str(arguments.get("key", "")).strip(), str(arguments.get("value", "")).strip())
                elif name == "forget_preference":
                    tool_result = _forget_preference(memory, str(arguments.get("key", "")).strip())
                else:
                    tool_result = _execute_tool_call(session_id, name, arguments, turn)
                yield {"type": "tool_result", "tool": name, "summary": _summarize_tool_result(name, tool_result)}
                messages.append({
                    "role": "tool",
                    "tool_call_id": tool_call.get("id", "missing_tool_call_id"),
                    "content": json.dumps(tool_result, ensure_ascii=False),
                })
            continue

        content = model_content
        if not content:
            yield {"type": "error", "content": "DeepSeek 没有生成可显示的回答。"}
            return
        content = _unescape_recipe_links(content)
        history.append({"role": "assistant", "content": content, "recipe_ids": turn.turn_recipe_ids})
        planner_repository.save_assistant_state(session_id, history, memory)
        yield {
            "type": "answer", "content": content, "tool_rounds": round_index,
            "recommended_recipe_ids": turn.turn_recipe_ids,
        }
        return

    yield {"type": "error", "content": "模型经过了太多轮查询仍未得出答案，请尝试缩小问题范围后重试。"}


def ask(session_id: str, user_text: str) -> dict[str, Any]:
    """Synchronous helper that collects ask_stream into a single result dict
    so the old non-streaming endpoint still works.

    Returns ``{"ok": true, "answer": str, "tool_rounds": int, "recommended_recipe_ids": list}``
    (matching the original ``ask`` return format).
    """
    collected: dict[str, Any] = {"ok": False, "error": "未知错误"}
    for event in ask_stream(session_id, user_text):
        if event["type"] == "answer":
            collected = {
                "ok": True,
                "answer": event.get("content", ""),
                "tool_rounds": event.get("tool_rounds", 0),
                "recommended_recipe_ids": event.get("recommended_recipe_ids", []),
            }
        elif event["type"] == "error":
            collected = {"ok": False, "error": event["content"]}
    return collected


def history(session_id: str) -> list[dict]:
    return planner_repository.load_assistant_state(session_id)["history"]


def clear_conversation(session_id: str) -> None:
    planner_repository.clear_assistant_state(session_id)
