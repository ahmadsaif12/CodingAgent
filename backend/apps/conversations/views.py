from rest_framework import viewsets
from rest_framework.exceptions import NotFound
from rest_framework.generics import get_object_or_404
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import Conversation, Message
from .serializers import (
    ConversationDetailSerializer,
    ConversationSerializer,
    CreateMessageSerializer,
    MessageSerializer,
)


class ConversationViewSet(viewsets.ModelViewSet):
    """All querysets are scoped to the owner -- users only ever see their own chats."""

    serializer_class = ConversationSerializer
    http_method_names = ["get", "post", "patch", "delete", "head", "options"]

    def get_queryset(self):
        qs = Conversation.objects.filter(user=self.request.user).prefetch_related("messages")
        q = self.request.query_params.get("search", "").strip()
        if q:
            qs = qs.filter(title__icontains=q)
        return qs

    def get_serializer_class(self):
        return ConversationDetailSerializer if self.action == "retrieve" else ConversationSerializer

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)


class MessageListCreateView(APIView):
    """GET/POST /api/conversations/{id}/messages/ (POST records a user message)."""

    def get_conversation(self, user, cid):
        try:
            cid = int(cid)
        except (TypeError, ValueError):
            raise NotFound("Conversation not found.")
        return get_object_or_404(Conversation, id=cid, user=user)

    def get(self, request, conversation_id):
        conversation = self.get_conversation(request.user, conversation_id)
        qs = conversation.messages.all()
        order = request.query_params.get("order", "asc").lower()
        if order == "desc":
            qs = qs.order_by("-created_at", "-id")
        else:
            qs = qs.order_by("created_at", "id")

        from rest_framework.pagination import PageNumberPagination

        paginator = PageNumberPagination()
        paginator.page_size = min(int(request.query_params.get("page_size", 30)), 100)
        result = paginator.paginate_queryset(qs, request, view=self)
        data = MessageSerializer(result, many=True).data
        # For desc order, reverse so client receives chronological order within the page.
        if order == "desc":
            data = list(reversed(data))
        return paginator.get_paginated_response(data)

    def post(self, request, conversation_id):
        conversation = self.get_conversation(request.user, conversation_id)
        serializer = CreateMessageSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        msg = Message.objects.create(
            conversation=conversation, role=Message.Role.USER, content=serializer.validated_data["content"]
        )
        if conversation.title in ("", "New Chat") and conversation.messages.filter(role="user").count() == 1:
            conversation.title = msg.content[:60].strip() or "New Chat"
            conversation.save(update_fields=["title", "updated_at"])
        return Response(MessageSerializer(msg).data, status=201)
