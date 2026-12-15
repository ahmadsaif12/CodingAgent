from rest_framework import serializers

from .models import UploadedImage
from .services import validate_upload


class UploadedImageSerializer(serializers.ModelSerializer):
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = UploadedImage
        fields = [
            "id", "conversation", "image", "image_url", "original_name", "content_type",
            "size_bytes", "description", "ocr_text", "vision_error", "created_at",
        ]
        read_only_fields = fields

    def get_image_url(self, obj):
        return obj.image.url if obj.image else None


class UploadImageSerializer(serializers.Serializer):
    file = serializers.ImageField()
    conversation_id = serializers.IntegerField(required=False, allow_null=True)
    question = serializers.CharField(required=False, allow_blank=True, max_length=4000)

    def validate_file(self, value):
        from django.core.exceptions import ValidationError as DjangoValidationError

        try:
            validate_upload(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages[0] if hasattr(exc, "messages") else str(exc))
        return value


class AskImageSerializer(serializers.Serializer):
    question = serializers.CharField(max_length=8000)
    conversation_id = serializers.IntegerField(required=False, allow_null=True)
