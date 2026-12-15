from rest_framework import serializers

from .models import AIProvider


class AIProviderPublicSerializer(serializers.ModelSerializer):
    """Public-safe: exposes only name/model/priority -- never keys or internal config."""

    class Meta:
        model = AIProvider
        fields = ["id", "name", "model_name", "strong_model", "is_active", "priority"]
        read_only_fields = fields
