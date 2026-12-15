import json
import logging

from django.http import StreamingHttpResponse
from rest_framework import serializers, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.conversations.models import Conversation
from apps.conversations.serializers import ConversationSerializer, MessageSerializer
from apps.providers.models import AIProvider
from apps.providers.serializers import AIProviderPublicSerializer

from .client import AllProvidersFailed, NonRetryableProviderError
from .providers import load_providers
from .services import complete_turn, stream_turn

logger = logging.getLogger(__name__)


class ChatRequestSerializer(serializers.Serializer):
    conversation_id = serializers.IntegerField(required=False, allow_null=True)
    message = serializers.CharField(required=False, allow_blank=True, max_length=32000)
    content = serializers.CharField(required=False, allow_blank=True, max_length=32000)
    model = serializers.CharField(required=False, allow_blank=True, max_length=200)
    strong = serializers.BooleanField(required=False, default=False)
    regenerate = serializers.BooleanField(required=False, default=False)
    edit_from_message_id = serializers.IntegerField(required=False, allow_null=True)
    image_ids = serializers.ListField(child=serializers.IntegerField(), required=False, default=list)

    def validate(self, attrs):
        if not attrs.get("regenerate") and not (attrs.get("message") or attrs.get("content") or "").strip():
            raise serializers.ValidationError({"message": "Message is required."})
        attrs["text"] = (attrs.get("message") or attrs.get("content") or "").strip()
        return attrs


def _owned_conversation(user, cid):
    if cid and not Conversation.objects.filter(id=cid, user=user).exists():
        return False
    return True


class ChatView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_scope = "ai_chat"

    def post(self, request):
        serializer = ChatRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        if not _owned_conversation(request.user, data.get("conversation_id")):
            return Response({"detail": "Conversation not found."}, status=status.HTTP_404_NOT_FOUND)
        try:
            conversation, user_msg, assistant = complete_turn(
                request.user, data.get("conversation_id"), data["text"] or None,
                model=data.get("model") or None, strong=data.get("strong", False),
                regenerate=data.get("regenerate", False),
                edit_from_message_id=data.get("edit_from_message_id"),
                image_ids=data.get("image_ids") or None,
            )
        except Conversation.DoesNotExist:
            return Response({"detail": "Conversation not found."}, status=status.HTTP_404_NOT_FOUND)
        except ValueError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        except NonRetryableProviderError:
            return Response({"detail": "AI provider rejected the request."}, status=status.HTTP_502_BAD_GATEWAY)
        except AllProvidersFailed:
            return Response({"detail": "All AI providers are unavailable. Please try again later."},
                            status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response({
            "conversation": ConversationSerializer(conversation).data,
            "user_message": MessageSerializer(user_msg).data,
            "assistant_message": MessageSerializer(assistant).data,
        })


class StreamChatView(APIView):
    """POST /api/ai/chat/stream/ and /api/conversations/{id}/stream/ -> SSE."""
    permission_classes = [IsAuthenticated]
    throttle_scope = "ai_chat"

    def post(self, request, conversation_id=None):
        serializer = ChatRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        cid = conversation_id or data.get("conversation_id")
        if not _owned_conversation(request.user, cid):
            return Response({"detail": "Conversation not found."}, status=status.HTTP_404_NOT_FOUND)

        def events():
            try:
                for event, payload in stream_turn(
                    request.user, cid, data["text"] or None,
                    model=data.get("model") or None, strong=data.get("strong", False),
                    regenerate=data.get("regenerate", False),
                    edit_from_message_id=data.get("edit_from_message_id"),
                    image_ids=data.get("image_ids") or None,
                ):
                    yield f"event: {event}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"
            except Conversation.DoesNotExist:
                yield f"event: error\ndata: {json.dumps({'detail': 'Conversation not found.'})}\n\n"
            except NonRetryableProviderError:
                yield f"event: error\ndata: {json.dumps({'detail': 'AI provider rejected the request.'})}\n\n"
            except AllProvidersFailed:
                yield f"event: error\ndata: {json.dumps({'detail': 'All AI providers are unavailable. Please try again later.'})}\n\n"
            except Exception:  # noqa: BLE001
                logger.exception("stream failed")
                yield f"event: error\ndata: {json.dumps({'detail': 'Internal stream error.'})}\n\n"

        response = StreamingHttpResponse(events(), content_type="text/event-stream")
        response["Cache-Control"] = "no-cache"
        response["X-Accel-Buffering"] = "no"
        return response


class ModelsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        env_providers = [p.public_dict() for p in load_providers()]
        db_providers = AIProviderPublicSerializer(AIProvider.objects.filter(is_active=True), many=True).data
        return Response({"providers": env_providers, "db_providers": db_providers})
