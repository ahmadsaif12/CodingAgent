import logging
from dataclasses import dataclass, field
from django.conf import settings
from .providers import load_providers

logger = logging.getLogger(__name__)
RETRYABLE_STATUS = {401, 402, 404, 429}


class AllProvidersFailed(Exception):
    def __init__(self, last_error):
        self.last_error = last_error
        super().__init__(f"All AI providers failed: {last_error}")


class NonRetryableProviderError(Exception):
    pass

@dataclass
class ChatResult:
    text: str
    provider: str
    model: str
    usage: dict = field(default_factory=dict)


def _status_of(exc) -> int | None:
    for attr in ("status_code", "status"):
        val = getattr(exc, attr, None)
        if isinstance(val, int):
            return val
    resp = getattr(exc, "response", None)
    val = getattr(resp, "status_code", None)
    return val if isinstance(val, int) else None


def _is_retryable(exc) -> bool:
    status = _status_of(exc)
    if status is not None:
        return status in RETRYABLE_STATUS or status >= 500
    name = type(exc).__name__.lower()
    return any(k in name for k in ("timeout", "connection", "connect"))


def _usage_dict(usage) -> dict:
    if usage is None:
        return {}
    if isinstance(usage, dict):
        return {k: usage.get(k) for k in ("prompt_tokens", "completion_tokens", "total_tokens")}
    return {
        "prompt_tokens": getattr(usage, "prompt_tokens", None),
        "completion_tokens": getattr(usage, "completion_tokens", None),
        "total_tokens": getattr(usage, "total_tokens", None),
    }


def default_client_factory(provider):
    from openai import OpenAI

    return OpenAI(api_key=provider.api_key, base_url=provider.base_url or None,
                  timeout=getattr(settings, "AI_PROVIDER_TIMEOUT", 120))


class ProviderChainClient:
    def __init__(self, providers=None, client_factory=None, max_attempts=None):
        self.providers = providers if providers is not None else load_providers()
        self.client_factory = client_factory or default_client_factory
        self.max_attempts = max_attempts or getattr(settings, "AI_MAX_PROVIDER_ATTEMPTS", 8)

    # -- attempt planning -------------------------------------------------
    def _attempts(self, model=None, strong=False):
        attempts, seen = [], set()
        for p in self.providers:
            ordered = []
            if model:
                ordered.append(model)
            if strong and p.strong_model:
                ordered.append(p.strong_model)
            ordered += p.models
            for m in ordered:
                key = (p.name, m)
                if key not in seen:
                    seen.add(key)
                    attempts.append((p, m))
        return attempts[: self.max_attempts]

    def _create(self, provider, model, messages, max_tokens, stream=False):
        client = self.client_factory(provider)
        kwargs = dict(model=model, messages=messages, stream=stream)
        if max_tokens:
            kwargs["max_tokens"] = max_tokens
        if stream:
            try:
                return client.chat.completions.create(stream_options={"include_usage": True}, **kwargs)
            except TypeError:
                return client.chat.completions.create(**kwargs)
        return client.chat.completions.create(**kwargs)

    # -- non-streaming ----------------------------------------------------
    def complete(self, messages, model=None, strong=False, max_tokens=None) -> ChatResult:
        if not self.providers:
            raise AllProvidersFailed("no AI providers configured (set OPENAI_API_KEY/OPENAI_MODEL)")
        max_tokens = max_tokens or getattr(settings, "AI_MAX_OUTPUT_TOKENS", 4096)
        last_error = None
        for provider, mdl in self._attempts(model, strong):
            try:
                resp = self._create(provider, mdl, messages, max_tokens)
            except Exception as exc:  # noqa: BLE001 - classified below
                if not _is_retryable(exc):
                    raise NonRetryableProviderError(f"provider={provider.name} model={mdl} status={_status_of(exc)}") from exc
                logger.warning("provider failed name=%s model=%s status=%s err=%s",
                               provider.name, mdl, _status_of(exc), type(exc).__name__)
                last_error = exc
                continue
            text = resp.choices[0].message.content or ""
            return ChatResult(text, provider.name, mdl, _usage_dict(getattr(resp, "usage", None)))
        raise AllProvidersFailed(last_error)

    # -- streaming ----------------------------------------------------------
    def stream(self, messages, model=None, strong=False, max_tokens=None):
        """Yield {"type":"delta","text":...} then a final {"type":"done",...} event."""
        if not self.providers:
            raise AllProvidersFailed("no AI providers configured (set OPENAI_API_KEY/OPENAI_MODEL)")
        max_tokens = max_tokens or getattr(settings, "AI_MAX_OUTPUT_TOKENS", 4096)
        last_error = None
        for provider, mdl in self._attempts(model, strong):
            started = False
            text_parts, usage = [], {}
            try:
                iterable = self._create(provider, mdl, messages, max_tokens, stream=True)
                for chunk in iterable:
                    if getattr(chunk, "usage", None) is not None:
                        usage = _usage_dict(chunk.usage)
                    choices = getattr(chunk, "choices", None) or []
                    if not choices:
                        continue
                    delta = getattr(getattr(choices[0], "delta", None), "content", None) or ""
                    if delta:
                        started = True
                        text_parts.append(delta)
                        yield {"type": "delta", "text": delta}
                yield {"type": "done", "provider": provider.name, "model": mdl, "usage": usage,
                       "text": "".join(text_parts)}
                return
            except Exception as exc:  # noqa: BLE001
                if started:  # never switch providers after a successful response started
                    raise
                if not _is_retryable(exc):
                    raise NonRetryableProviderError(f"provider={provider.name} model={mdl} status={_status_of(exc)}") from exc
                logger.warning("stream provider failed name=%s model=%s status=%s err=%s",
                               provider.name, mdl, _status_of(exc), type(exc).__name__)
                last_error = exc
                continue
        raise AllProvidersFailed(last_error)
