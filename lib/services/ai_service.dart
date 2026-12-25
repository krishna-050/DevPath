import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class AiService {
  static const String _workerUrl =
      'https://learning-path-ai.krishnac-personal.workers.dev/chat';

  Future<String> sendMessage({
    required String message,
    List<Map<String, String>>? history,
  }) async {
    try {
      // Check whether the user is logged in.
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Your session has expired. Please login again.');
      }

      // Get Firebase ID token.
      final idToken = await user.getIdToken();

      if (idToken == null) {
        throw Exception('Unable to verify your account. Please login again.');
      }

      // Payload supporting text and conversation context history
      final Map<String, dynamic> payload = {
        'message': message,
      };

      if (history != null && history.isNotEmpty) {
        payload['history'] = history;
      }

      // Send request to Cloudflare Worker.
      final response = await http
          .post(
            Uri.parse(_workerUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data['reply'] ?? 'Sorry, I could not generate a response.';
      }

      throw Exception(
        data['error'] ?? 'Something went wrong. Please try again.',
      );
    } catch (e) {
      throw Exception('AI Error: $e');
    }
  }

  void resetChat() {
    // Session state is managed by client history
  }
}
