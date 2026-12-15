from django.conf import settings
from django.http import HttpResponse
from rest_framework import serializers, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .services import build_project_zip, extract_code_blocks


class ExtractRequestSerializer(serializers.Serializer):
    content = serializers.CharField()


class DownloadRequestSerializer(serializers.Serializer):
    content = serializers.CharField()
    index = serializers.IntegerField(required=False, allow_null=True)  # None => project ZIP


class ExtractCodeView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = ExtractRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        return Response({"blocks": extract_code_blocks(serializer.validated_data["content"])})


class DownloadCodeView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = DownloadRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        content = serializer.validated_data["content"]
        index = serializer.validated_data.get("index")
        blocks = extract_code_blocks(content)
        if index is not None:
            if index < 0 or index >= len(blocks):
                return Response({"detail": "Code block not found."}, status=status.HTTP_404_NOT_FOUND)
            block = blocks[index]
            response = HttpResponse(block["code"], content_type="text/plain; charset=utf-8")
            response["Content-Disposition"] = f'attachment; filename="{block["filename"].split("/")[-1]}"'
            return response
        response = HttpResponse(build_project_zip(content), content_type="application/zip")
        response["Content-Disposition"] = 'attachment; filename="ai_project.zip"'
        return response


class ExecuteCodeView(APIView):
    """Optional sandbox execution -- intentionally disabled until isolated
    container execution (CPU/memory/time/network limits) is implemented.
    User code is never executed in the Django process."""

    permission_classes = [IsAuthenticated]

    def post(self, request):
        if not getattr(settings, "CODE_EXECUTION_ENABLED", False):
            return Response(
                {"detail": "Code execution is disabled: sandbox is not implemented yet."},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return Response(
            {"detail": "Sandbox execution is not implemented yet."},
            status=status.HTTP_501_NOT_IMPLEMENTED,
        )
