from types import SimpleNamespace
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.test import TestCase
from rest_framework.test import APIClient

from apps.ai_engine.client import ProviderChainClient
from apps.ai_engine.providers import ProviderConfig
from apps.ai_engine.services import complete_turn
from apps.conversations.models import Conversation

User = get_user_model()


class FakeStatusError(Exception):
    def __init__(self, status_code):
        self.status_code = status_code
        super().__init__(f"HTTP {status_code}")


def fake_factory(behaviour):
    """behaviour: dict provider_name -> list of outcomes ('ok-text' or exception)."""
    def factory(provider):
        outcomes = behaviour[provider.name]

        class Completions:
            def create(inner_self, model=None, messages=None, stream=False, **kw):
                outcome = outcomes.pop(0)
                if isinstance(outcome, Exception):
                    raise outcome
                if stream:
                    return iter([
                        SimpleNamespace(choices=[SimpleNamespace(delta=SimpleNamespace(content=outcome[:3]))], usage=None),
                        SimpleNamespace(choices=[SimpleNamespace(delta=SimpleNamespace(content=outcome[3:]))], usage=None),
                    ])
                return SimpleNamespace(
                    choices=[SimpleNamespace(message=SimpleNamespace(content=outcome))],
                    usage=SimpleNamespace(prompt_tokens=10, completion_tokens=5, total_tokens=15),
                )
        return SimpleNamespace(chat=SimpleNamespace(completions=Completions()))
    return factory


PROVIDERS = [
    ProviderConfig(0, "primary", "k1", "https://openrouter.ai/api/v1", "m1"),
    ProviderConfig(1, "fallback-2", "k2", "https://openrouter.ai/api/v1", "m2"),
]


class FallbackTests(TestCase):
    def test_429_falls_back_to_next_provider(self):
        client = ProviderChainClient(providers=PROVIDERS, client_factory=fake_factory({
            "primary": [FakeStatusError(429), FakeStatusError(429)],  # model m1 attempt (only 1 cand)
            "fallback-2": ["print('hi')"],
        }), max_attempts=8)
        result = client.complete([{"role": "user", "content": "hi"}])
        self.assertEqual(result.text, "print('hi')")
        self.assertEqual(result.provider, "fallback-2")

    def test_non_retryable_raises_immediately(self):
        from apps.ai_engine.client import NonRetryableProviderError
        client = ProviderChainClient(providers=PROVIDERS, client_factory=fake_factory({
            "primary": [FakeStatusError(400)], "fallback-2": ["unused"]}), max_attempts=8)
        with self.assertRaises(NonRetryableProviderError):
            client.complete([{"role": "user", "content": "hi"}])

    def test_stream_fallback_before_first_token(self):
        client = ProviderChainClient(providers=PROVIDERS, client_factory=fake_factory({
            "primary": [FakeStatusError(503)], "fallback-2": ["abcdef"]}), max_attempts=8)
        events = list(client.stream([{"role": "user", "content": "hi"}]))
        self.assertEqual(events[-1]["type"], "done")
        self.assertEqual(events[-1]["text"], "abcdef")
        self.assertEqual(events[-1]["provider"], "fallback-2")


class ChatServiceTests(TestCase):
    def setUp(self):
        cache.clear()
        self.user = User.objects.create_user(username="alice", email="a@x.io", password="Str0ng!Pass99")

    def test_complete_turn_persists_and_keeps_context(self):
        class FakeClient:
            def complete(self, messages, model=None, strong=False):
                return SimpleNamespace(text="```python\n# file: calc.py\nx=1\n```", provider="primary",
                                       model="m1", usage={"prompt_tokens": 3, "completion_tokens": 4, "total_tokens": 7})
        conv, user_msg, assistant = complete_turn(self.user, None, "Write a Python calculator", client=FakeClient())
        self.assertEqual(conv.title, "Write a Python calculator")
        self.assertEqual(assistant.token_usage["total_tokens"], 7)
        # follow-up reuses same conversation + history
        seen = {}

        class FakeClient2:
            def complete(self, messages, model=None, strong=False):
                seen["contents"] = [m["content"] for m in messages]
                return SimpleNamespace(text="updated", provider="primary", model="m1", usage={})

        complete_turn(self.user, conv.id, "Now add multiplication", client=FakeClient2())
        self.assertTrue(any("calculator" in c for c in seen["contents"]))
        self.assertEqual(Conversation.objects.get(id=conv.id).messages.count(), 4)

    def test_chat_endpoints_require_auth_and_models_hide_keys(self):
        api = APIClient()
        self.assertEqual(api.post("/api/ai/chat/", {"message": "hi"}, format="json").status_code, 401)
        api.force_authenticate(self.user)
        with patch("apps.ai_engine.views.load_providers", return_value=PROVIDERS):
            r = api.get("/api/ai/models/")
        self.assertEqual(r.status_code, 200)
        self.assertNotIn("k1", r.content.decode())
        self.assertEqual(r.data["providers"][0]["default_model"], "m1")
