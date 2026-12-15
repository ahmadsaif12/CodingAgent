"""Sync AIProvider metadata rows from env provider config (keys stay in env only)."""
import logging

from .models import AIProvider

logger = logging.getLogger(__name__)


def sync_providers_from_env(providers=None):
    if providers is None:
        from apps.ai_engine.providers import load_providers

        providers = load_providers()
    created = updated = 0
    for p in providers:
        _obj, was_created = AIProvider.objects.update_or_create(
            name=p.name,
            defaults={
                "model_name": p.model,
                "strong_model": p.strong_model or "",
                "base_url": p.base_url or "",
                "is_active": True,
                "priority": p.priority,
            },
        )
        created, updated = created + was_created, updated + (not was_created)
    logger.info("providers synced: created=%s updated=%s", created, updated)
    return {"created": created, "updated": updated}
