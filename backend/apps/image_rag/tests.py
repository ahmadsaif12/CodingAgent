import io
from types import SimpleNamespace
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings
from PIL import Image
from rest_framework.test import APIClient

from apps.image_rag.models import UploadedImage
from apps.image_rag.services import ask_about_images, retrieve_images, upload_and_ask, validate_upload

User = get_user_model()


def png_bytes(color="red"):
    buf = io.BytesIO()
    Image.new("RGB", (32, 24), color).save(buf, format="PNG")
    return buf.getvalue()


def uploaded(name="calc.png", color="red"):
    return SimpleUploadedFile(name, png_bytes(color), content_type="image/png")


class FakeVisionClient:
    """Vision describe returns calculator text; text complete echoes grounded context."""
    def complete(self, messages, model=None, strong=False):
        content = messages[-1]["content"]
        if isinstance(content, list):  # vision call
            return SimpleNamespace(
                text="Screenshot of a Python calculator app with buttons 7 8 9 and def add(a, b)",
                provider="primary", model="vision-model",
                usage={"prompt_tokens": 5, "completion_tokens": 9, "total_tokens": 14},
            )
        joined = " ".join(m["content"] for m in messages if isinstance(m.get("content"), str))
        assert "calculator" in joined.lower(), "RAG context missing from prompt"
        return SimpleNamespace(
            text="The image shows a Python calculator; add() adds two numbers.",
            provider="primary", model="text-model",
            usage={"prompt_tokens": 20, "completion_tokens": 11, "total_tokens": 31},
        )


@override_settings(MEDIA_ROOT="/tmp/opencode/test-media")
class ImageRagTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = User.objects.create_user(username="alice", email="a@x.io", password="Str0ng!Pass99")
        self.other = User.objects.create_user(username="bob", email="b@x.io", password="Str0ng!Pass99")

    @patch("apps.image_rag.services.ocr_text", return_value="def add(a, b):")
    def test_upload_describes_and_answers_with_rag(self, _ocr):
        image, conversation, user_msg, assistant = upload_and_ask(
            self.user, uploaded(), question="What does this calculator do?", client=FakeVisionClient(),
        )
        self.assertIn("calculator", image.description.lower())
        self.assertEqual(image.ocr_text, "def add(a, b):")
        self.assertEqual(user_msg.image_id, image.id)
        self.assertIn("calculator", assistant.content.lower())
        self.assertEqual(assistant.token_usage["image_ids"], [image.id])

    @patch("apps.image_rag.services.ocr_text", return_value="")
    def test_retrieval_picks_relevant_image(self, _ocr):
        calc = UploadedImage.objects.create(
            user=self.user, image=uploaded("calc.png"), original_name="calc.png",
            description="Python calculator screenshot with buttons")
        recipe = UploadedImage.objects.create(
            user=self.user, image=uploaded("cake.png", "blue"), original_name="cake.png",
            description="Chocolate cake recipe photo with baking instructions")
        top = retrieve_images(self.user, "how does the calculator add numbers?")
        self.assertEqual(top[0].id, calc.id)
        self.assertNotIn(recipe.id, [i.id for i in top[:1]])

    def test_ask_grounded_in_uploaded_image(self):
        img = UploadedImage.objects.create(
            user=self.user, image=uploaded("calc.png"), original_name="calc.png",
            description="Python calculator screenshot")
        conversation, _u, assistant = ask_about_images(
            self.user, "What app is in the picture?", focus_image=img, client=FakeVisionClient())
        self.assertIn("calculator", assistant.content.lower())

    def test_validate_upload_rejects_non_image(self):
        fake = SimpleUploadedFile("notes.txt.png", b"hello world not an image", content_type="image/png")
        with self.assertRaises(Exception):
            validate_upload(fake)
        text_file = SimpleUploadedFile("a.txt", b"hi", content_type="text/plain")
        with self.assertRaises(Exception):
            validate_upload(text_file)

    def test_api_upload_and_ownership_isolation(self):
        api = APIClient()
        api.force_authenticate(self.user)
        fake_client = FakeVisionClient()
        with patch("apps.image_rag.views.upload_and_ask") as mock_upload, \
             patch("apps.image_rag.services.get_client", return_value=fake_client):
            # Directly exercise the real service behind a test client via ask endpoint instead:
            pass
        # create an image record for alice, bob must not see/ask/delete it
        img = UploadedImage.objects.create(
            user=self.user, image=uploaded("calc.png"), original_name="calc.png",
            description="Python calculator screenshot")
        api.force_authenticate(self.other)
        self.assertEqual(api.get("/api/images/").data["count"], 0)
        self.assertEqual(api.get(f"/api/images/{img.id}/").status_code, 404)
        self.assertEqual(api.post(f"/api/images/{img.id}/ask/", {"question": "hi"}, format="json").status_code, 404)
        self.assertEqual(api.delete(f"/api/images/{img.id}/").status_code, 404)
        api.force_authenticate(self.user)
        self.assertEqual(api.get("/api/images/").data["count"], 1)
        # upload via API (vision client patched)
        with patch("apps.image_rag.services.ocr_text", return_value=""), \
             patch("apps.image_rag.services.get_client", return_value=fake_client):
            r = api.post("/api/images/", {"file": uploaded("shot.png", "green"), "question": "What is this?"},
                         format="multipart")
        self.assertEqual(r.status_code, 201, getattr(r, "content", b""))
        self.assertIn("calculator", r.data["assistant_message"]["content"].lower())
        self.assertEqual(r.data["image"]["image_url"].startswith("/media/"), True)
