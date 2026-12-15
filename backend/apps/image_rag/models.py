from django.conf import settings
from django.db import models


class UploadedImage(models.Model):
    """An image uploaded by a user, plus its RAG knowledge (vision description,
    OCR text, optional embedding) used to answer questions about it."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="uploaded_images")
    conversation = models.ForeignKey(
        "conversations.Conversation", on_delete=models.SET_NULL, null=True, blank=True,
        related_name="images",
    )
    image = models.ImageField(upload_to="images/%Y/%m/")
    original_name = models.CharField(max_length=255, blank=True, default="")
    content_type = models.CharField(max_length=100, blank=True, default="")
    size_bytes = models.PositiveIntegerField(default=0)
    description = models.TextField(blank=True, default="")   # vision-model description
    ocr_text = models.TextField(blank=True, default="")       # text extracted from the picture
    embedding = models.JSONField(null=True, blank=True)       # list[float] when an embedding model is configured
    embedding_model = models.CharField(max_length=200, blank=True, default="")
    vision_error = models.TextField(blank=True, default="")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["user", "-created_at"], name="img_user_created_idx"),
            models.Index(fields=["user", "conversation"], name="img_user_conv_idx"),
        ]

    def __str__(self):
        return self.original_name or f"image-{self.pk}"

    @property
    def document_text(self):
        return "\n".join(p for p in [self.original_name, self.description, self.ocr_text] if p)
