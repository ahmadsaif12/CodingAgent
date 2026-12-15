from django.urls import path
from rest_framework.routers import DefaultRouter

from apps.ai_engine.views import StreamChatView

from .views import ConversationViewSet, MessageListCreateView

router = DefaultRouter()
router.register(r"", ConversationViewSet, basename="conversation")

urlpatterns = [
    path("<int:conversation_id>/messages/", MessageListCreateView.as_view(), name="conversation-messages"),
    path("<int:conversation_id>/stream/", StreamChatView.as_view(), name="conversation-stream"),
] + router.urls
