from django.urls import path

from .views import ChatView, ModelsView, StreamChatView

urlpatterns = [
    path("models/", ModelsView.as_view(), name="ai-models"),
    path("chat/", ChatView.as_view(), name="ai-chat"),
    path("chat/stream/", StreamChatView.as_view(), name="ai-chat-stream"),
]
