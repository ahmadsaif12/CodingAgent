from django.db import models


class AIProvider(models.Model):
    """Provider metadata only. API keys are NEVER stored here -- env vars only."""

    name = models.CharField(max_length=100, unique=True)
    model_name = models.CharField(max_length=200)
    strong_model = models.CharField(max_length=200, blank=True, default="")
    base_url = models.URLField(max_length=500, blank=True, default="")  # host only; not a secret, not exposed publicly
    is_active = models.BooleanField(default=True)
    priority = models.PositiveIntegerField(default=100)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["priority"]
        indexes = [models.Index(fields=["is_active", "priority"], name="provider_active_idx")]

    def __str__(self):
        return f"{self.name}: {self.model_name}"
