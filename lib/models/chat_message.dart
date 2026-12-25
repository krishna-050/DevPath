
class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timeStamp;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timeStamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'isUser': isUser,
      'timeStamp': timeStamp.toIso8601String(),
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      text: json['text'] as String? ?? '',
      isUser: json['isUser'] as bool? ?? false,
      timeStamp: json['timeStamp'] != null
          ? DateTime.tryParse(json['timeStamp'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
