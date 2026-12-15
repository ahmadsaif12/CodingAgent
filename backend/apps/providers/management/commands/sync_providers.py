from django.core.management.base import BaseCommand

from apps.providers.sync import sync_providers_from_env


class Command(BaseCommand):
    help = "Sync AIProvider metadata rows from OPENAI_* env vars (keys are not stored)."

    def handle(self, *args, **options):
        result = sync_providers_from_env()
        self.stdout.write(self.style.SUCCESS(f"Done: {result}"))
