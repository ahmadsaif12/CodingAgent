"""Chat turn orchestration, kept out of views: conversation lookup, context,
exact-match caching (hash of full context -- never stale across contexts),
persistence, auto-titling, token tracking, regenerate/edit support."""
import hashlib
import json
import logging

from django.conf import settings
from django.core.cache import cache

from apps.conversations.models import Conversation, Message

from .client import ProviderChainClient
from .context import build_messages, estimate_tokens

logger = logging.getLogger(__name__)


def get_client() -> ProviderChainClient:
    return ProviderChainClient()


def get_or_create_conversation(user, conversation_id=None) -> Conversation:
    if conversation_id:
        return Conversation.objects.get(id=conversation_id, user=user)
    return Conversation.objects.create(user=user, title="New Chat")


def _auto_title(conversation: Conversation, user_content: str) -> None:
    if conversation.title in ("", "New Chat"):
        conversation.title = (user_content.strip().splitlines() or ["New Chat"])[0][:60] or "New Chat"
        conversation.save(update_fields=["title", "updated_at"])


def _cache_key(messages, model, strong) -> str:
    raw = json.dumps({"m": messages, "model": model, "strong": strong}, sort_keys=True, ensure_ascii=False)
    return "ai:exact:" + hashlib.sha256(raw.encode()).hexdigest()


def _usage_with_estimate(result_text, usage, messages) -> dict:
    usage = dict(usage or {})
    if not usage.get("total_tokens"):
        prompt = sum(estimate_tokens(m["content"]) for m in messages)
        completion = estimate_tokens(result_text)
        usage = {"prompt_tokens": prompt, "completion_tokens": completion, "total_tokens": prompt + completion,
                 "estimated": True}
    return usage

def prepare_turn(user, conversation_id, content, regenerate=False, edit_from_message_id=None):
    """Returns (conversation, user_message|None, messages_for_llm, cache_key_parts)."""
    conversation = get_or_create_conversation(user, conversation_id)
    if edit_from_message_id:
        target = conversation.messages.filter(id=edit_from_message_id, role=Message.Role.USER).first()
        if target is None:
            raise ValueError("Message to edit not found in this conversation.")
        
       #edit and deleting the settings drop
        conversation.messages.filter(created_at__gte=target.created_at).delete()
    if regenerate:
        last_user = conversation.messages.filter(role=Message.Role.USER).order_by("-created_at").first()
        if last_user is None:
            raise ValueError("No user message to regenerate from.")
        conversation.messages.filter(role=Message.Role.ASSISTANT, created_at__gt=last_user.created_at).delete()
        return conversation, last_user, build_messages(conversation), last_user.content
    user_msg = Message.objects.create(conversation=conversation, role=Message.Role.USER, content=content)
    _auto_title(conversation, content)
    return conversation, user_msg, build_messages(conversation, None), content


def _inject_image_context(user, messages, image_ids, seed_text):
    """RAG: ground a chat turn in the user's uploaded images (by id and/or retrieval)."""
    if not image_ids and not seed_text:
        return messages
    try:
        from apps.image_rag.models import UploadedImage
        from apps.image_rag.services import image_context_text, retrieve_images

        images = list(UploadedImage.objects.filter(user=user, id__in=image_ids or []))
        retrieved = retrieve_images(user, seed_text or "", top_k=2)
        merged, seen = [], set()
        for img in [*images, *retrieved]:
            if img.pk not in seen:
                seen.add(img.pk)
                merged.append(img)
        ctx = image_context_text(merged[:3])
        if ctx:
            messages = [messages[0], {"role": "system", "content": ctx}, *messages[1:]]
    except Exception:  # noqa: BLE001 - image context is best-effort, chat must not break
        logger.warning("image context injection failed", exc_info=True)
    return messages


def complete_turn(user, conversation_id=None, content=None, model=None, strong=False,
                  regenerate=False, client=None, edit_from_message_id=None, image_ids=None) -> tuple[Conversation, Message, Message]:
    conversation, user_msg, messages, cache_seed = prepare_turn(
        user, conversation_id, content, regenerate, edit_from_message_id=edit_from_message_id)
    messages = _inject_image_context(user, messages, image_ids, cache_seed)
    client = client or get_client()
    key = _cache_key(messages, model, strong)
    cached = None
    if getattr(settings, "AI_CACHE_ENABLED", True):
        try:
            cached = cache.get(key)
        except Exception:
            logger.warning("ai cache read failed", exc_info=True)
    if cached:
        logger.info("ai cache hit conversation=%s", conversation.pk)
        result_text, provider, model_used, usage = cached["text"], cached["provider"], cached["model"], cached["usage"]
    else:
        result = client.complete(messages, model=model, strong=strong)
        result_text, provider, model_used = result.text, result.provider, result.model
        usage = _usage_with_estimate(result_text, result.usage, messages)
        if getattr(settings, "AI_CACHE_ENABLED", True):
            try:
                cache.set(key, {"text": result_text, "provider": provider, "model": model_used, "usage": usage},
                          timeout=getattr(settings, "AI_CACHE_TTL", 300))
            except Exception:
                logger.warning("ai cache write failed", exc_info=True)
    assistant = Message.objects.create(
        conversation=conversation, role=Message.Role.ASSISTANT, content=result_text,
        model=model_used, token_usage={**usage, "provider": provider},
    )
    conversation.save(update_fields=["updated_at"])
    return conversation, user_msg, assistant


def stream_turn(user, conversation_id=None, content=None, model=None, strong=False,
                regenerate=False, client=None, edit_from_message_id=None, image_ids=None):
    """Generator of (event, payload) SSE-ready tuples. Saves partial text if aborted."""
    conversation, user_msg, messages, _seed = prepare_turn(
        user, conversation_id, content, regenerate, edit_from_message_id=edit_from_message_id)
    messages = _inject_image_context(user, messages, image_ids, _seed)
    client = client or get_client()
    yield "meta", {"conversation_id": conversation.pk, "user_message_id": user_msg.pk}

    key = _cache_key(messages, model, strong)
    cached = None
    if getattr(settings, "AI_CACHE_ENABLED", True):
        try:
            cached = cache.get(key)
        except Exception:
            logger.warning("ai cache read failed", exc_info=True)

    if cached:
        logger.info("ai stream cache hit conversation=%s", conversation.pk)
        text = cached["text"]
        provider = cached["provider"]
        model_used = cached["model"]
        usage = cached.get("usage", {})
        # Yield cached text in small chunks so the UI still feels like streaming
        chunk_size = 20
        for i in range(0, len(text), chunk_size):
            yield "delta", {"text": text[i:i + chunk_size]}
        assistant = Message.objects.create(
            conversation=conversation, role=Message.Role.ASSISTANT, content=text,
            model=model_used, token_usage={**usage, "provider": provider},
        )
        conversation.save(update_fields=["updated_at"])
        yield "done", {"conversation_id": conversation.pk, "assistant_message_id": assistant.pk,
                       "model": model_used, "provider": provider, "token_usage": assistant.token_usage,
                       "cached": True}
        return

    parts, provider, model_used, usage = [], "", model or "", {}
    try:
        for event in client.stream(messages, model=model, strong=strong):
            if event["type"] == "delta":
                parts.append(event["text"])
                yield "delta", {"text": event["text"]}
            elif event["type"] == "done":
                provider, model_used, usage = event["provider"], event["model"], event.get("usage") or {}
    except GeneratorExit:
        if parts:
            Message.objects.create(conversation=conversation, role=Message.Role.ASSISTANT, content="".join(parts),
                                   model=model_used, token_usage={"partial": True, "provider": provider})
        raise
    text = "".join(parts)
    usage = _usage_with_estimate(text, usage, messages)
    assistant = Message.objects.create(
        conversation=conversation, role=Message.Role.ASSISTANT, content=text,
        model=model_used, token_usage={**usage, "provider": provider},
    )
    conversation.save(update_fields=["updated_at"])

    # Cache the result so identical future questions return instantly (no LLM call)
    if getattr(settings, "AI_CACHE_ENABLED", True):
        try:
            cache.set(key, {"text": text, "provider": provider, "model": model_used, "usage": usage},
                      timeout=getattr(settings, "AI_CACHE_TTL", 300))
        except Exception:
            logger.warning("ai cache write failed", exc_info=True)

    yield "done", {"conversation_id": conversation.pk, "assistant_message_id": assistant.pk,
                   "model": model_used, "provider": provider, "token_usage": assistant.token_usage,
                   "cached": False}
