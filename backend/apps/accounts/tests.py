from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from rest_framework.test import APIClient

User = get_user_model()


class AuthTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.payload = {
            "full_name": "Test User", "username": "alice", "email": "alice@example.com",
            "password": "Str0ng!Pass99", "password_confirm": "Str0ng!Pass99",
        }

    def test_register_login_profile_logout(self):
        r = self.client.post("/api/auth/register/", self.payload, format="json")
        self.assertEqual(r.status_code, 201, r.content)
        self.assertNotIn("access", r.data)
        self.assertNotIn("refresh", r.data)
        # duplicate email rejected
        r2 = self.client.post("/api/auth/register/", self.payload, format="json")
        self.assertEqual(r2.status_code, 400)
        # login by email and by username
        for ident in ("alice@example.com", "alice", "ALICE@EXAMPLE.COM"):
            r3 = self.client.post("/api/auth/login/", {"identifier": ident, "password": "Str0ng!Pass99"}, format="json")
            self.assertEqual(r3.status_code, 200, (ident, r3.content))
        tokens = r3.data
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {tokens['access']}")
        profile = self.client.get("/api/auth/profile/")
        self.assertEqual(profile.data["username"], "alice")
        patched = self.client.patch("/api/auth/profile/", {"full_name": "Alice A"}, format="json")
        self.assertEqual(patched.data["full_name"], "Alice A")
        out = self.client.post("/api/auth/logout/", {"refresh": tokens["refresh"]}, format="json")
        self.assertEqual(out.status_code, 200)
        # blacklisted refresh can no longer be used
        bad = self.client.post("/api/auth/token/refresh/", {"refresh": tokens["refresh"]}, format="json")
        self.assertEqual(bad.status_code, 401)

    @override_settings(DEBUG=True)
    def test_password_mismatch_and_reset_flow(self):
        bad = dict(self.payload, password_confirm="different")
        self.assertEqual(self.client.post("/api/auth/register/", bad, format="json").status_code, 400)
        self.client.post("/api/auth/register/", self.payload, format="json")
        reset = self.client.post("/api/auth/password-reset/", {"email": "alice@example.com"}, format="json")
        self.assertEqual(reset.status_code, 200)
        self.assertIn("token", reset.data)  # DEBUG mode returns dev token
        confirm = self.client.post("/api/auth/password-reset/confirm/", {
            "uid": reset.data["uid"], "token": reset.data["token"], "new_password": "N3w!Passw0rdz"}, format="json")
        self.assertEqual(confirm.status_code, 200, confirm.content)
        login = self.client.post("/api/auth/login/", {"identifier": "alice", "password": "N3w!Passw0rdz"}, format="json")
        self.assertEqual(login.status_code, 200)
