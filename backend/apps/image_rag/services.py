"""Image RAG: validate -> vision describe -> OCR -> (optional) embed -> retrieve -> answer.

Retrieval is per-user over their own uploaded images. When OPENAI_EMBEDDING_MODEL
is configured, answers use embedding cosine similarity blended with lexical
(TF-cosine) scoring; otherwise lexical scoring alone. Vision calls go through
the same env provider chain/fallback as chat.
"""
import base64
import io
import logging
import math
import re
from collections import Counter

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import UploadedFile

from apps.conversations.models import Conversation, Message
from apps.ai_engine.client import AllProvidersFailed, NonRetryableProviderError, ProviderChainClient
from apps.ai_engine.context import build_messages
from apps.ai_engine.prompts import SYSTEM_PROMPT

from .models import UploadedImage

logger = logging.getLogger(__name__)

ALLOWED_CONTENT_TYPES = {"image/jpeg", "image/png", "image/webp", "image/gif"}
ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".gif"}
_STOPWORDS = {"the", "a", "an", "is", "are", "what", "this", "that", "it", "in", "on", "of", "to", "and", "or", "show", "image", "picture", "photo", "please", "tell", "me"}


def get_client() -> ProviderChainClient:
    return ProviderChainClient()


def validate_upload(uploaded: UploadedFile) -> None:
    max_bytes = getattr(settings, "IMAGE_MAX_UPLOAD_MB", 10) * 1024 * 1024
    if uploaded.size and uploaded.size > max_bytes:
        raise ValidationError(f"Image too large (max {max_bytes // (1024 * 1024)} MB).")
    ext = "." + uploaded.name.rsplit(".", 1)[-1].lower() if "." in uploaded.name else ""
    content_type = (getattr(uploaded, "content_type", "") or "").lower()
    if ext not in ALLOWED_EXTENSIONS or (content_type and content_type not in ALLOWED_CONTENT_TYPES):
        raise ValidationError("Unsupported image type. Use JPG, PNG, WebP or GIF.")
    # Magic-byte sanity check (don't trust extension/content-type alone).
    head = uploaded.read(12) if hasattr(uploaded, "read") else b""
    try:
        uploaded.seek(0)
    except Exception:
        pass
    ok = head.startswith((b"\xff\xd8\xff", b"\x89PNG", b"GIF8")) or (head[:4] == b"RIFF" and head[8:12] == b"WEBP")
    if head and not ok:
        raise ValidationError("File content is not a valid image.")


def vision_bytes(image_path, max_dim=1568) -> bytes:
    """Downscaled JPEG bytes for the vision model (bounds tokens/cost)."""
    try:
        from PIL import Image, ImageOps

        with Image.open(image_path) as img:
            img = ImageOps.exif_transpose(img).convert("RGB")
            img.thumbnail((max_dim, max_dim))
            buf = io.BytesIO()
            img.save(buf, format="JPEG", quality=85)
            return buf.getvalue()
    except Exception:
        with open(image_path, "rb") as fh:
            return fh.read()


def ocr_text(image_path) -> str:
    try:
        import pytesseract
        from PIL import Image

        with Image.open(image_path) as img:
            return (pytesseract.image_to_string(img) or "").strip()
    except Exception as exc:  # tesseract binary/library unavailable -> OCR optional
        logger.info("OCR unavailable: %s", type(exc).__name__)
        return ""


def describe_image(image: UploadedImage, question: str = "", client=None) -> None:
    """Fill image.description via the vision-capable provider chain."""
    client = client or get_client()
    data = base64.b64encode(vision_bytes(image.image.path)).decode()
    prompt = (
        "Describe this image in detail for a programming assistant. Cover: subjects/objects, "
        "any visible text, code, error messages, UI elements or diagrams (quote text verbatim), "
        "and anything a developer would need to answer questions about it."
    )
    if question:
        prompt += f" Pay special attention to: {question}"
    messages = [{
        "role": "user",
        "content": [
            {"type": "text", "text": prompt},
            {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{data}"}},
        ],
    }]
    try:
        result = client.complete(messages)
        image.description = result.text or ""
        image.vision_error = ""
    except (AllProvidersFailed, NonRetryableProviderError) as exc:
        logger.warning("vision failed for image=%s err=%s", image.pk, type(exc).__name__)
        image.description = ""
        image.vision_error = f"Vision provider unavailable ({type(exc).__name__})."


def embed_text(text: str, client=None):
    """Returns (embedding|None, model). Only when OPENAI_EMBEDDING_MODEL is set."""
    model = getattr(settings, "OPENAI_EMBEDDING_MODEL", "")
    if not model or not text.strip():
        return None, ""
    client = client or get_client()
    if not client.providers:
        return None, ""
    try:
        sdk = client.client_factory(client.providers[0])
        resp = sdk.embeddings.create(model=model, input=text[:8000])
        return list(resp.data[0].embedding), model
    except Exception as exc:  # noqa: BLE001 - embeddings optional, lexical fallback covers it
        logger.warning("embedding failed: %s", type(exc).__name__)
        return None, ""


def _tokens(text: str) -> list[str]:
    return [t for t in re.findall(r"[a-z0-9_+#.]+", (text or "").lower()) if t not in _STOPWORDS and len(t) > 1]


def _tf_cosine(a: list[str], b: list[str]) -> float:
    if not a or not b:
        return 0.0
    ca, cb = Counter(a), Counter(b)
    dot = sum(ca[t] * cb[t] for t in ca.keys() & cb.keys())
    denom = math.sqrt(sum(v * v for v in ca.values())) * math.sqrt(sum(v * v for v in cb.values()))
    return dot / denom if denom else 0.0


def _cosine(a, b) -> float:
    if not a or not b or len(a) != len(b):
        return 0.0
    dot = sum(x * y for x, y in zip(a, b))
    denom = math.sqrt(sum(x * x for x in a)) * math.sqrt(sum(y * y for y in b))
    return dot / denom if denom else 0.0


def retrieve_images(user, query: str, top_k: int = 3, client=None, focus=None):
    """Top relevant UploadedImage rows for this user (focus image always first)."""
    images = list(UploadedImage.objects.filter(user=user).order_by("-created_at")[:50])
    scored = []
    query_tokens = _tokens(query)
    query_embedding, emb_model = (None, "")
    if getattr(settings, "OPENAI_EMBEDDING_MODEL", ""):
        query_embedding, emb_model = embed_text(query, client=client)
    for img in images:
        lexical = _tf_cosine(query_tokens, _tokens(img.document_text))
        score = lexical
        if query_embedding and img.embedding and img.embedding_model == emb_model:
            score = 0.7 * _cosine(query_embedding, img.embedding) + 0.3 * lexical
        if focus is not None and img.pk == focus.pk:
            score = max(score, 1.0)
        if score > 0:
            scored.append((score, img))
    scored.sort(key=lambda pair: pair[0], reverse=True)
    return [img for _s, img in scored[:top_k]]


def image_context_text(images) -> str:
    if not images:
        return ""
    parts = ["The user uploaded these images earlier. Use their extracted knowledge to answer:"]
    for img in images:
        parts.append(
            f"\n[Image: {img.original_name}]\nDescription: {img.description or '(no description)'}\n"
            f"OCR text: {img.ocr_text or '(none)'}"
        )
    return "\n".join(parts)


def _auto_title(conversation, text):
    if conversation.title in ("", "New Chat"):
        conversation.title = (text.strip().splitlines() or ["New Chat"])[0][:60] or "New Chat"
        conversation.save(update_fields=["title", "updated_at"])


def _answer(user, conversation, question, context_images, focus_image, client):
    client = client or get_client()
    messages = build_messages(conversation, question)
    ctx = image_context_text(context_images)
    if ctx:
        messages.insert(1, {"role": "system", "content": ctx})
    result = client.complete(messages)
    token_usage = dict(result.usage or {})
    token_usage["provider"] = result.provider
    token_usage["image_ids"] = [img.pk for img in context_images]
    user_msg = Message.objects.create(
        conversation=conversation, role=Message.Role.USER, content=question, image=focus_image,
    )
    assistant = Message.objects.create(
        conversation=conversation, role=Message.Role.ASSISTANT, content=result.text,
        model=result.model, token_usage=token_usage, image=focus_image,
    )
    conversation.save(update_fields=["updated_at"])
    return user_msg, assistant


def upload_and_ask(user, uploaded, conversation_id=None, question="", client=None):
    validate_upload(uploaded)
    conversation = None
    if conversation_id:
        conversation = Conversation.objects.get(id=conversation_id, user=user)
    image = UploadedImage.objects.create(
        user=user, conversation=conversation, image=uploaded,
        original_name=uploaded.name, content_type=getattr(uploaded, "content_type", "") or "",
        size_bytes=uploaded.size or 0,
    )
    describe_image(image, question=question, client=client)
    image.ocr_text = ocr_text(image.image.path)
    embedding, emb_model = embed_text(image.document_text, client=client)
    image.embedding, image.embedding_model = embedding, emb_model
    image.save(update_fields=["description", "ocr_text", "embedding", "embedding_model", "vision_error"])

    if conversation is None:
        conversation = Conversation.objects.create(user=user, title="New Chat")
        image.conversation = conversation
        image.save(update_fields=["conversation"])
    q = (question or "").strip() or "Describe this image in detail and extract any code or text in it."
    _auto_title(conversation, q if question else f"🖼 {image.original_name}")
    context_images = retrieve_images(
        user, q, top_k=getattr(settings, "IMAGE_RETRIEVAL_TOP_K", 3), client=client, focus=image,
    )
    if image not in context_images:
        context_images = [image, *context_images]
    user_msg, assistant = _answer(user, conversation, q, context_images, image, client)
    return image, conversation, user_msg, assistant


def ask_about_images(user, question, conversation_id=None, focus_image=None, client=None):
    conversation = None
    if conversation_id:
        conversation = Conversation.objects.get(id=conversation_id, user=user)
    elif focus_image is not None and focus_image.conversation_id:
        conversation = focus_image.conversation
    if conversation is None:
        conversation = Conversation.objects.create(user=user, title="New Chat")
    q = (question or "").strip()
    if not q:
        raise ValidationError("question is required.")
    _auto_title(conversation, q)
    context_images = retrieve_images(
        user, q, top_k=getattr(settings, "IMAGE_RETRIEVAL_TOP_K", 3), client=client, focus=focus_image,
    )
    if focus_image is not None and focus_image not in context_images:
        context_images = [focus_image, *context_images]
    user_msg, assistant = _answer(user, conversation, q, context_images, focus_image, client)
    return conversation, user_msg, assistant
