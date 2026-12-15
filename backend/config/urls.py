from django.conf import settings
from django.contrib import admin
from django.http import JsonResponse
from django.urls import include, path, re_path
from django.views.static import serve


def health(_request):
    return JsonResponse({"status": "ok", "service": "ai-coding-agent-backend"})


urlpatterns = [
    path("admin/", admin.site.urls),
    path("api/health/", health),
    path("api/auth/", include("apps.accounts.urls")),
    path("api/conversations/", include("apps.conversations.urls")),
    path("api/ai/", include("apps.ai_engine.urls")),
    path("api/code/", include("apps.code_agent.urls")),
    path("api/images/", include("apps.image_rag.urls")),
    # Media serving for demo/Docker (in production serve MEDIA_ROOT via nginx/CDN).
    re_path(r"^media/(?P<path>.*)$", serve, {"document_root": settings.MEDIA_ROOT}),
]
