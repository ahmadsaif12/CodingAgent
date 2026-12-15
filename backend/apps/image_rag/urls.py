from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import UploadedImageViewSet

router = DefaultRouter()
router.register(r"", UploadedImageViewSet, basename="image")

urlpatterns = [path("", include(router.urls))]
