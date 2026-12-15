"""Conversation context building: system prompt + bounded recent history."""

import logging
from django.conf import settings
from .prompts import SYSTEM_PROMPT
logger = logging.getLogger(__name__)


def estimate_tokens(text: str) -> int:
    return max(1, len(text or "") // 4)

def build_messages(conversation, new_user_content: str | None = None) -> list[dict]:
    """Last AI_CONTEXT_WINDOW messages, trimmed to AI_MAX_INPUT_CHARS of history."""
    window = max(1, getattr(settings, "AI_CONTEXT_WINDOW", 20))
    max_chars = max(4000, getattr(settings, "AI_MAX_INPUT_CHARS", 32000))
    history = list(conversation.messages.exclude(role="system").order_by("-created_at")[:window])
    history.reverse()
    messages, total = [{"role": "system", "content": SYSTEM_PROMPT}], 0
    for msg in history:
        if msg.role == "user" and new_user_content is not None and msg.content == new_user_content \
                and msg is history[-1]:
            continue  # new message appended below (avoid duplicate)
        total += len(msg.content)
        if total > max_chars:
            logger.info("context trimmed for conversation=%s", conversation.pk)
            break
        messages.append({"role": msg.role, "content": msg.content})
    if new_user_content is not None:
        messages.append({"role": "user", "content": new_user_content})
    return messages
