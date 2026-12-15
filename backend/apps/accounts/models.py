from django.contrib.auth.models import AbstractUser
from django.db import models

class User(AbstractUser):
    full_name = models.CharField(max_length=150, blank=True)
    email = models.EmailField(unique=True)

    class Meta:
        indexes = [models.Index(fields=["email"], name="user_email_idx")]
    def __str__(self):
        return self.username
