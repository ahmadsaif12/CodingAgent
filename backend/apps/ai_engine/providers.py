"""Env-driven provider chain (slots 1..5). Keys live only in env vars."""
import os
from dataclasses import dataclass


@dataclass(frozen=True)
class ProviderConfig:
    index: int            # 0-based slot
    name: str             # e.g. "primary", "fallback-2" -- safe to log/display
    api_key: str
    base_url: str
    model: str
    strong_model: str = ""
    priority: int = 100

    @property
    def models(self):
        """Default model first, then strong model, de-duplicated (non-empty only)."""
        out = []
        for m in (self.model, self.strong_model):
            if m and m not in out:
                out.append(m)
        return out

    def public_dict(self):
        return {
            "id": self.name,
            "provider": self.name,
            "priority": self.priority,
            "is_active": True,
            "models": self.models,
            "default_model": self.model,
            "has_strong_model": bool(self.strong_model),
        }


def _slot(i: int) -> ProviderConfig | None:
    suffix = "" if i == 0 else f"_{i + 1}"
    key = os.getenv(f"OPENAI_API_KEY{suffix}", "").strip()
    model = os.getenv(f"OPENAI_MODEL{suffix}", "").strip()
    if not key or not model:
        return None
    return ProviderConfig(
        index=i,
        name="primary" if i == 0 else f"fallback-{i + 1}",
        api_key=key,
        base_url=os.getenv(f"OPENAI_BASE_URL{suffix}", "https://openrouter.ai/api/v1").strip(),
        model=model,
        strong_model=os.getenv(f"OPENAI_STRONG_MODEL{suffix}", "").strip(),
        priority=(i + 1) * 10,
    )


def load_providers() -> list[ProviderConfig]:
    return [p for p in (_slot(i) for i in range(5)) if p is not None]
