from rest_framework import serializers

from .models import Conversation, Message


class MessageSerializer(serializers.ModelSerializer):
    image_url = serializers.SerializerMethodField()

    class Meta:
        model = Message
        fields = ["id", "conversation", "image", "image_url", "role", "content", "model", "token_usage", "created_at"]
        read_only_fields = ["id", "conversation", "image", "model", "token_usage", "created_at"]

    def get_image_url(self, obj):
        if obj.image_id and obj.image and obj.image.image:
            return obj.image.image.url
        return None


class ConversationSerializer(serializers.ModelSerializer):
    message_count = serializers.SerializerMethodField()

    class Meta:
        model = Conversation
        fields = ["id", "title", "created_at", "updated_at", "message_count"]
        read_only_fields = ["id", "created_at", "updated_at"]

    def get_message_count(self, obj):
        return obj.messages.count()


class ConversationDetailSerializer(ConversationSerializer):
    messages = MessageSerializer(many=True, read_only=True)

    class Meta(ConversationSerializer.Meta):
        fields = ConversationSerializer.Meta.fields + ["messages"]


class CreateMessageSerializer(serializers.Serializer):
    content = serializers.CharField(max_length=32000)
    role = serializers.ChoiceField(choices=["user"], required=False, default="user")
