import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ChatController extends GetxController {
  final TextEditingController textController = TextEditingController();
  var messages = <Map<String, String>>[].obs;
  var isLoading = false.obs;
  var isListening = false.obs;
  var micAvailable = false.obs;
  var finalText = "".obs;

  late stt.SpeechToText speechToText;
  final apiKey = dotenv.env['GROQ_API_KEY'] ?? '';
  final apiUrl = 'https://api.groq.com/openai/v1/chat/completions';

  @override
  void onInit() {
    super.onInit();
    speechToText = stt.SpeechToText();
    _checkMic();
    _checkApiKey();
  }

  void _checkApiKey() {
    if (apiKey.isEmpty) {
      Get.snackbar("Error", "GROQ_API_KEY is missing");
    }
  }

  Future<void> _checkMic() async {
    micAvailable.value = await speechToText.initialize(
      onStatus: (status) {
        if (status == "notListening") {
          isListening.value = false;
        }
      },
      onError: (error) {
        print('Speech Error: $error');
      },
    );
  }

  Future<String> sendToGroq(String message) async {
    final url = Uri.parse(apiUrl);
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $apiKey',
    };
    final body = jsonEncode({
      "model": "llama3-70b-8192",
      "messages": [
        {"role": "system", "content": "You are a helpful assistant."},
        {"role": "user", "content": message}
      ],
      "max_tokens": 512,
    });

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['choices'] != null && data['choices'].isNotEmpty) {
        return data['choices'][0]['message']['content'] ?? '';
      }
      return "No response from AI.";
    } else {
      try {
        final errorData = jsonDecode(response.body);
        return "Error: ${errorData['error']['message'] ?? 'Unknown error'}";
      } catch (_) {
        return "Error: ${response.body}";
      }
    }
  }

  void sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    messages.add({'role': 'user', 'text': text});
    isLoading.value = true;

    final reply = await sendToGroq(text);
    messages.add({'role': 'bot', 'text': reply});

    isLoading.value = false;
  }

  void toggleListening() async {
    if (!isListening.value) {
      if (!micAvailable.value) {
        print("Microphone not available");
        return;
      }
      isListening.value = true;

      await speechToText.listen(
        localeId: "en_US",
        listenFor: const Duration(minutes: 40), // longer listening window
        pauseFor: const Duration(seconds: 3), // tolerate silence
        partialResults: true,
        onResult: (result) {
          finalText.value = result.recognizedWords;
          textController.text = finalText.value;
          textController.selection = TextSelection.fromPosition(
            TextPosition(offset: textController.text.length),
          );
        },
      );
    } else {
      isListening.value = false;
      await speechToText.stop();
    }
  }
}
