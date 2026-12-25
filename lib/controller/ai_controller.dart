import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:dev_path/models/chat_message.dart';
import 'package:dev_path/services/ai_service.dart';
import 'package:dev_path/services/user_storage_service.dart';

class AiController extends GetxController {
  AiController({UserStorageService? storage})
      : _storage = storage ?? UserStorageService.instance;

  final UserStorageService _storage;
  final AiService _aiService = AiService();

  static const String _chatStorageKey = 'ai_chat_history_messages';
  static const String _defaultWelcomeMessage =
      'Hello! 👋 I am your Personal AI mentor. Ask me anything about programming, concepts, or interview prep!';

  final RxList<ChatMessage> messages = <ChatMessage>[].obs;
  final RxBool isTyping = false.obs;

  @override
  void onInit() {
    super.onInit();
    loadChatHistory();
  }

  void loadChatHistory() {
    try {
      final rawData = _storage.read(_chatStorageKey);
      if (rawData is List && rawData.isNotEmpty) {
        final List<ChatMessage> loaded = [];
        for (final item in rawData) {
          if (item is Map) {
            loaded.add(ChatMessage.fromJson(Map<String, dynamic>.from(item)));
          }
        }
        if (loaded.isNotEmpty) {
          messages.assignAll(loaded);
          return;
        }
      }
    } catch (e) {
      debugPrint('[AiController] Error loading chat history: $e');
    }

    // Default welcome message if no history exists
    messages.assignAll([
      ChatMessage(
        text: _defaultWelcomeMessage,
        isUser: false,
        timeStamp: DateTime.now(),
      ),
    ]);
  }

  void _persistChatHistory() {
    try {
      final List<Map<String, dynamic>> jsonList =
          messages.map((m) => m.toJson()).toList();
      _storage.write(_chatStorageKey, jsonList);
    } catch (e) {
      debugPrint('[AiController] Error persisting chat history: $e');
    }
  }

  /// Builds recent conversation history (last 6 messages) for multi-turn context
  List<Map<String, String>> _buildRecentHistory() {
    final recent = messages
        .where((m) => m.text != _defaultWelcomeMessage)
        .toList();

    final startIndex = recent.length > 6 ? recent.length - 6 : 0;
    final slice = recent.sublist(startIndex);

    return slice.map((m) {
      return {
        'role': m.isUser ? 'user' : 'assistant',
        'content': m.text,
      };
    }).toList();
  }

  Future<void> sendMessage(String message) async {
    final query = message.trim();

    if (query.isEmpty || isTyping.value) return;

    // Capture context history before appending current user message
    final history = _buildRecentHistory();

    messages.add(
      ChatMessage(
        text: query,
        isUser: true,
        timeStamp: DateTime.now(),
      ),
    );
    _persistChatHistory();

    isTyping.value = true;

    try {
      final reply = await _aiService.sendMessage(
        message: query,
        history: history,
      );

      messages.add(
        ChatMessage(
          text: reply,
          isUser: false,
          timeStamp: DateTime.now(),
        ),
      );
      _persistChatHistory();
    } catch (e, stackTrace) {
      debugPrint('AI ERROR: $e');
      debugPrint('AI STACKTRACE: $stackTrace');

      messages.add(
        ChatMessage(
          text: 'Sorry! Something went wrong. Please try again.',
          isUser: false,
          timeStamp: DateTime.now(),
        ),
      );
      _persistChatHistory();
    } finally {
      isTyping.value = false;
    }
  }

  void clearChat() {
    _aiService.resetChat();
    messages.clear();

    messages.add(
      ChatMessage(
        text: 'Fresh start! 😊 What would you like to know?',
        isUser: false,
        timeStamp: DateTime.now(),
      ),
    );

    _persistChatHistory();
  }
}
