import logging

from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from apps.ai_engine.client import AllProvidersFailed, NonRetryableProviderError
from apps.conversations.models import Conversation
from apps.conversations.serializers import ConversationSerializer, MessageSerializer

from .models import UploadedImage
from .serializers import AskImageSerializer, UploadedImageSerializer, UploadImageSerializer
from .services import ask_about_images, upload_and_ask

logger = logging.getLogger(__name__)


class UploadedImageViewSet(viewsets.ModelViewSet):
    """POST /api/images/ (upload + optional question), GET list/detail,
    POST /api/images/{id}/ask/, DELETE /api/images/{id}/."""

    serializer_class = UploadedImageSerializer
    permission_classes = [IsAuthenticated]
    # JSONParser needed for the ask action; multipart for upload.
    parser_classes = [MultiPartParser, FormParser, JSONParser]
    http_method_names = ["get", "post", "delete", "head", "options"]

    def get_queryset(self):
        return UploadedImage.objects.filter(user=self.request.user)

    def create(self, request, *args, **kwargs):
        serializer = UploadImageSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            image, conversation, user_msg, assistant = upload_and_ask(
                request.user, data["file"],
                conversation_id=data.get("conversation_id"),
                question=data.get("question", ""),
            )
        except Conversation.DoesNotExist:
            return Response({"detail": "Conversation not found."}, status=status.HTTP_404_NOT_FOUND)
        except DjangoValidationError as exc:
            return Response({"detail": exc.messages[0] if hasattr(exc, "messages") else str(exc)},
                            status=status.HTTP_400_BAD_REQUEST)
        except (AllProvidersFailed, NonRetryableProviderError):
            return Response({"detail": "All AI providers are unavailable. Please try again later."},
                            status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response({
            "image": UploadedImageSerializer(image).data,
            "conversation": ConversationSerializer(conversation).data,
            "user_message": MessageSerializer(user_msg).data,
            "assistant_message": MessageSerializer(assistant).data,
        }, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["post"])
    def ask(self, request, pk=None):
        image = self.get_object()
        serializer = AskImageSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            conversation, user_msg, assistant = ask_about_images(
                request.user, data["question"],
                conversation_id=data.get("conversation_id"), focus_image=image,
            )
        except Conversation.DoesNotExist:
            return Response({"detail": "Conversation not found."}, status=status.HTTP_404_NOT_FOUND)
        except DjangoValidationError as exc:
            return Response({"detail": exc.messages[0] if hasattr(exc, "messages") else str(exc)},
                            status=status.HTTP_400_BAD_REQUEST)
        except (AllProvidersFailed, NonRetryableProviderError):
            return Response({"detail": "All AI providers are unavailable. Please try again later."},
                            status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response({
            "image": UploadedImageSerializer(image).data,
            "conversation": ConversationSerializer(conversation).data,
            "user_message": MessageSerializer(user_msg).data,
            "assistant_message": MessageSerializer(assistant).data,
        })
