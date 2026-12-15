from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

User = get_user_model()


class ConversationIsolationTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        for name in ("alice", "bob"):
            u = User.objects.create_user(username=name, email=f"{name}@x.io", password="Str0ng!Pass99")
            setattr(self, name + "_user", u)

    def _login(self, name):
        r = self.client.post("/api/auth/login/", {"identifier": name, "password": "Str0ng!Pass99"}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {r.data['access']}")

    def test_users_only_see_own_conversations(self):
        self._login("alice")
        conv = self.client.post("/api/conversations/", {"title": "Alice chat"}, format="json").data
        msg = self.client.post(f"/api/conversations/{conv['id']}/messages/",
                               {"content": "Write a Python calculator"}, format="json")
        self.assertEqual(msg.status_code, 201, msg.content)

        self._login("bob")
        listing = self.client.get("/api/conversations/")
        self.assertEqual(listing.data["count"], 0)
        self.assertEqual(self.client.get(f"/api/conversations/{conv['id']}/").status_code, 404)
        self.assertEqual(self.client.get(f"/api/conversations/{conv['id']}/messages/").status_code, 404)
        self.assertEqual(self.client.delete(f"/api/conversations/{conv['id']}/").status_code, 404)

        self._login("alice")
        detail = self.client.get(f"/api/conversations/{conv['id']}/")
        self.assertEqual(len(detail.data["messages"]), 1)
        self.assertEqual(self.client.delete(f"/api/conversations/{conv['id']}/").status_code, 204)
