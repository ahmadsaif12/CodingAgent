from django.urls import path

from .views import DownloadCodeView, ExecuteCodeView, ExtractCodeView

urlpatterns = [
    path("extract/", ExtractCodeView.as_view(), name="code-extract"),
    path("download/", DownloadCodeView.as_view(), name="code-download"),
    path("execute/", ExecuteCodeView.as_view(), name="code-execute"),
]
