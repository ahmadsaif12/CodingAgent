"""Django settings -- all secrets/config come from environment (.env)."""
import os
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")
load_dotenv(BASE_DIR.parent / ".env", override=False)


def env_bool(name, default=False):
    return os.getenv(name, str(default)).strip().lower() in ("1", "true", "yes", "on")


def env_int(name, default):
    try:
        return int(os.getenv(name, default))
    except (TypeError, ValueError):
        return default


SECRET_KEY = os.getenv("DJANGO_SECRET_KEY", "dev-insecure-change-me")
DEBUG = env_bool("DEBUG", True)
ALLOWED_HOSTS = [h.strip() for h in os.getenv("ALLOWED_HOSTS", "localhost,127.0.0.1").split(",") if h.strip()]
if DEBUG:
    # Dev/LAN demo: allow any Host (e.g. opening the app from a phone via
    # http://<pc-lan-ip>:5000). Production (DEBUG=False) must set real hosts.
    ALLOWED_HOSTS = ["*"]

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "corsheaders",
    "rest_framework",
    "rest_framework_simplejwt.token_blacklist",
    "apps.accounts",
    "apps.conversations",
    "apps.providers",
    "apps.ai_engine",
    "apps.code_agent",
    "apps.image_rag",
]

MIDDLEWARE = [
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

TEMPLATES = [{
    "BACKEND": "django.template.backends.django.DjangoTemplates",
    "DIRS": [], "APP_DIRS": True,
    "OPTIONS": {"context_processors": [
        "django.template.context_processors.request",
        "django.contrib.auth.context_processors.auth",
        "django.contrib.messages.context_processors.messages",
    ]},
}]

ROOT_URLCONF = "config.urls"
WSGI_APPLICATION = "config.wsgi.application"
ASGI_APPLICATION = "config.asgi.application"
AUTH_USER_MODEL = "accounts.User"
AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 8}},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

# --- Database: DATABASE_URL=postgresql://... when set, else local SQLite ---
_db_url = os.getenv("DATABASE_URL", "").strip()
if _db_url.startswith(("postgres://", "postgresql://")) and "USER" not in _db_url.split("@")[0]:
    _p = urlparse(_db_url)
    # Cloud Postgres (Neon/Supabase/Render) requires SSL: honour ?sslmode=require
    # in the URL (previously dropped) by passing it as a connection OPTION.
    _q = parse_qs(_p.query)
    _opts = {k: _q[k][0] for k in ("sslmode", "channel_binding") if k in _q}
    DATABASES = {"default": {
        "ENGINE": "django.db.backends.postgresql",
        "NAME": _p.path.lstrip("/") or "coding_agent",
        "USER": _p.username or "",
        "PASSWORD": _p.password or "",
        "HOST": _p.hostname or "localhost",
        "PORT": _p.port or 5432,
        **({"OPTIONS": _opts} if _opts else {}),
    }}
else:
    DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "db.sqlite3"}}

# --- Cache / Redis ---
REDIS_URL = os.getenv("REDIS_URL", "").strip()
if REDIS_URL:
    CACHES = {"default": {"BACKEND": "django.core.cache.backends.redis.RedisCache", "LOCATION": REDIS_URL,
                            "OPTIONS": {"socket_connect_timeout": 2, "socket_timeout": 2}}}
else:
    CACHES = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache"}}

LANGUAGE_CODE = "en-us"
TIME_ZONE = "UTC"
USE_I18N = True
USE_TZ = True
STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
# Serve collected static (admin CSS/JS) via WhiteNoise when DEBUG=False (cloud).
STORAGES = {"default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
            "staticfiles": {"BACKEND": "whitenoise.storage.CompressedStaticFilesStorage"}}
# Behind Render/other HTTPS proxies: trust X-Forwarded-Proto + explicit origins.
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
CSRF_TRUSTED_ORIGINS = [o.strip() for o in os.getenv("CSRF_TRUSTED_ORIGINS", "").split(",") if o.strip()]
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# --- CORS ---
if DEBUG and env_bool("CORS_ALLOW_ALL", True):
    CORS_ALLOW_ALL_ORIGINS = True
else:
    CORS_ALLOWED_ORIGINS = [o.strip() for o in os.getenv("CORS_ALLOWED_ORIGINS", "http://localhost:5000,http://localhost:8000").split(",") if o.strip()]
CORS_ALLOW_CREDENTIALS = True

# --- DRF / JWT ---
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": ("rest_framework_simplejwt.authentication.JWTAuthentication",),
    "DEFAULT_PERMISSION_CLASSES": ("rest_framework.permissions.IsAuthenticated",),
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 20,
    "DEFAULT_THROTTLE_CLASSES": (
        "rest_framework.throttling.AnonRateThrottle",
        "rest_framework.throttling.UserRateThrottle",
        "rest_framework.throttling.ScopedRateThrottle",
    ),
    "DEFAULT_THROTTLE_RATES": {
        "anon": "100/day",
        "user": "5000/day",
        "ai_chat": os.getenv("AI_THROTTLE", "30/min"),
        "auth": "60/min",
    },
}

from datetime import timedelta  # noqa: E402
SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=env_int("JWT_ACCESS_MINUTES", 60)),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=env_int("JWT_REFRESH_DAYS", 7)),
    "ROTATE_REFRESH_TOKENS": True,
    "BLACKLIST_AFTER_ROTATION": True,
    "AUTH_HEADER_TYPES": ("Bearer",),
}

# --- AI engine (keys live ONLY here, never in DB/serializers) ---
AI_CONTEXT_WINDOW = env_int("AI_CONTEXT_WINDOW", 20)          # max past messages sent to LLM
AI_MAX_INPUT_CHARS = env_int("AI_MAX_INPUT_CHARS", 32000)
AI_MAX_OUTPUT_TOKENS = env_int("AI_MAX_OUTPUT_TOKENS", 4096)
AI_CACHE_ENABLED = env_bool("AI_CACHE_ENABLED", True)
AI_CACHE_TTL = env_int("AI_CACHE_TTL", 86400)  # 24 hours: repeat questions return instantly
AI_PROVIDER_TIMEOUT = env_int("AI_PROVIDER_TIMEOUT", 120)
AI_MAX_PROVIDER_ATTEMPTS = env_int("AI_MAX_PROVIDER_ATTEMPTS", 5)
CODE_EXECUTION_ENABLED = env_bool("CODE_EXECUTION_ENABLED", False)  # sandbox not implemented -> disabled

# --- Image RAG ---
MEDIA_URL = "/media/"
MEDIA_ROOT = BASE_DIR / "media"
IMAGE_MAX_UPLOAD_MB = env_int("IMAGE_MAX_UPLOAD_MB", 10)
IMAGE_RETRIEVAL_TOP_K = env_int("IMAGE_RETRIEVAL_TOP_K", 3)
OPENAI_EMBEDDING_MODEL = os.getenv("OPENAI_EMBEDDING_MODEL", "").strip()  # optional; lexical retrieval when empty

# --- External data API (loaded from env; never exposed via API) ---
DATA_API_KEY = os.getenv("DATA_API_KEY", "")
DATA_API_KEY_HEADER = os.getenv("DATA_API_KEY_HEADER", "X-API-Key")
DATA_API_KEY_PREFIX = os.getenv("DATA_API_KEY_PREFIX", "")

EMAIL_BACKEND = os.getenv("DJANGO_EMAIL_BACKEND", "django.core.mail.backends.console.EmailBackend")
PASSWORD_RESET_TIMEOUT = env_int("PASSWORD_RESET_TIMEOUT", 3600)

LOGGING = {
    "version": 1, "disable_existing_loggers": False,
    "formatters": {"simple": {"format": "[{levelname}] {name}: {message}", "style": "{"}},
    "handlers": {"console": {"class": "logging.StreamHandler", "formatter": "simple"}},
    "root": {"handlers": ["console"], "level": os.getenv("LOG_LEVEL", "INFO")},
    "loggers": {"apps.ai_engine": {"handlers": ["console"], "level": "INFO", "propagate": False}},
}
