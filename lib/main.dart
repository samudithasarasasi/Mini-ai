import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: 'assets/.env');

  runApp(const MiniAIApp());
}

class MiniAIApp extends StatelessWidget {
  const MiniAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MiniAI',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F8FC),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B5FEF)),
        fontFamily: 'Roboto',
      ),
      home: const ChatScreen(),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController messageController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  final List<Map<String, dynamic>> messages = [];

  bool isLoading = false;

  // Stores the previous Gemini interaction.
  // This allows Gemini to remember the conversation.
  String? previousInteractionId;

  @override
  void dispose() {
    messageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  // ============================================================
  // GEMINI 3.6 FLASH - INTERACTIONS API
  // ============================================================

  Future<String> askGemini(String question) async {
    final apiKey = dotenv.env['GEMINI_API_KEY'];

    if (apiKey == null || apiKey.trim().isEmpty) {
      return 'API key not found.\n\nPlease check your assets/.env file.';
    }

    const model = 'gemini-3.6-flash';

    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/interactions',
    );

    try {
      final Map<String, dynamic> requestBody = {
        'model': model,
        'input': question,
        'system_instruction': '''
You are MiniAI, a friendly and helpful AI assistant.

Your job is to:
- Give clear and useful answers.
- Keep explanations easy to understand.
- Understand both English and Sinhala.
- If the user asks in Sinhala, answer in Sinhala.
- If the user asks in English, answer in English.
- Help with programming, education, ideas, writing and general questions.
- Do not unnecessarily make answers complicated.
''',
      };

      // Continue the existing conversation if an interaction exists.
      if (previousInteractionId != null) {
        requestBody['previous_interaction_id'] = previousInteractionId;
      }

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
        body: jsonEncode(requestBody),
      );

      // ========================================================
      // SUCCESS
      // ========================================================

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // Save interaction ID for the next message.
        if (data['id'] != null) {
          previousInteractionId = data['id'].toString();
        }

        // Gemini Interactions API returns model output
        // inside the steps array.
        final steps = data['steps'];

        if (steps != null && steps is List) {
          for (final step in steps) {
            if (step is Map && step['type'] == 'model_output') {
              final content = step['content'];

              if (content is List) {
                for (final item in content) {
                  if (item is Map &&
                      item['type'] == 'text' &&
                      item['text'] != null) {
                    final answer = item['text'].toString().trim();

                    if (answer.isNotEmpty) {
                      return answer;
                    }
                  }
                }
              }
            }
          }
        }

        return 'I could not generate a response.';
      }

      // ========================================================
      // API ERROR
      // ========================================================

      try {
        final errorData = jsonDecode(response.body);

        final errorMessage =
            errorData['error']?['message'] ?? 'Unknown Gemini API error';

        return '''
Gemini Error

Status: ${response.statusCode}

$errorMessage
''';
      } catch (_) {
        return '''
Gemini API Error

Status Code: ${response.statusCode}
''';
      }
    } catch (e) {
      return '''
Connection error.

Please check:
• Internet connection
• Gemini API key
• assets/.env file
• API access
''';
    }
  }

  // ============================================================
  // SEND MESSAGE
  // ============================================================

  Future<void> sendMessage() async {
    final text = messageController.text.trim();

    if (text.isEmpty || isLoading) {
      return;
    }

    setState(() {
      messages.add({'message': text, 'isUser': true});

      isLoading = true;
    });

    messageController.clear();

    _scrollToBottom();

    final answer = await askGemini(text);

    if (!mounted) {
      return;
    }

    setState(() {
      messages.add({'message': answer, 'isUser': false});

      isLoading = false;
    });

    _scrollToBottom();
  }

  // ============================================================
  // CLEAR CHAT
  // ============================================================

  void clearChat() {
    setState(() {
      messages.clear();

      // Important:
      // Clear the Gemini conversation as well.
      previousInteractionId = null;
    });
  }

  // ============================================================
  // SCROLL
  // ============================================================

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) {
        return;
      }

      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  // ============================================================
  // QUICK QUESTION
  // ============================================================

  void sendQuickQuestion(String question) {
    messageController.text = question;
    sendMessage();
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),

            Expanded(
              child: messages.isEmpty
                  ? _buildWelcomeScreen()
                  : _buildChatMessages(),
            ),

            if (isLoading) _buildTypingIndicator(),

            _buildInputArea(),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TOP BAR
  // ============================================================

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5B5FEF), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),

          const SizedBox(width: 12),

          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MiniAI',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF171827),
                  ),
                ),
                Text(
                  'Gemini 3.6 Flash',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),

          IconButton(
            onPressed: messages.isEmpty ? null : clearChat,
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: 'Clear chat',
          ),
        ],
      ),
    );
  }

  // ============================================================
  // WELCOME SCREEN
  // ============================================================

  Widget _buildWelcomeScreen() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
      child: Column(
        children: [
          const SizedBox(height: 20),

          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5B5FEF), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5B5FEF).withOpacity(0.25),
                  blurRadius: 25,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: Colors.white,
              size: 38,
            ),
          ),

          const SizedBox(height: 24),

          const Text(
            'How can I help you?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFF171827),
            ),
          ),

          const SizedBox(height: 10),

          const Text(
            'Ask MiniAI anything. Get ideas,\n'
            'learn something new, or write with AI.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.5, color: Colors.grey),
          ),

          const SizedBox(height: 30),

          _buildQuickCard(
            icon: Icons.lightbulb_outline_rounded,
            title: 'Get Ideas',
            subtitle: 'Generate creative ideas',
            question: 'Give me 5 creative app ideas for students.',
          ),

          _buildQuickCard(
            icon: Icons.edit_note_rounded,
            title: 'Writing',
            subtitle: 'Help me write something',
            question: 'Help me write a professional email.',
          ),

          _buildQuickCard(
            icon: Icons.code_rounded,
            title: 'Coding',
            subtitle: 'Get programming help',
            question: 'Explain Flutter to me as a beginner.',
          ),

          _buildQuickCard(
            icon: Icons.school_outlined,
            title: 'Learn',
            subtitle: 'Explain difficult topics',
            question: 'Explain artificial intelligence simply.',
          ),

          const SizedBox(height: 15),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF0FF),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Row(
              children: [
                Icon(Icons.auto_awesome, color: Color(0xFF5B5FEF)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Powered by Gemini 3.6 Flash',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF3F42A5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // QUICK CARD
  // ============================================================

  Widget _buildQuickCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String question,
  }) {
    return GestureDetector(
      onTap: () => sendQuickQuestion(question),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE8E8EF)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF0FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: const Color(0xFF5B5FEF)),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            ),

            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 15,
              color: Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // CHAT MESSAGES
  // ============================================================

  Widget _buildChatMessages() {
    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];

        final bool isUser = message['isUser'] == true;

        return _buildMessageBubble(message['message'].toString(), isUser);
      },
    );
  }

  // ============================================================
  // MESSAGE BUBBLE
  // ============================================================

  Widget _buildMessageBubble(String message, bool isUser) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF5B5FEF) : const Color(0xFFEEF0FF),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 5),
            bottomRight: Radius.circular(isUser ? 5 : 18),
          ),
        ),
        child: Text(
          message,
          style: TextStyle(
            fontSize: 15,
            height: 1.45,
            color: isUser ? Colors.white : const Color(0xFF171827),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TYPING INDICATOR
  // ============================================================

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF0FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 7,
                  height: 7,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text(
                  'MiniAI is thinking...',
                  style: TextStyle(color: Color(0xFF555555), fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INPUT AREA
  // ============================================================

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: messageController,
              textInputAction: TextInputAction.send,
              minLines: 1,
              maxLines: 4,
              onSubmitted: (_) => sendMessage(),
              decoration: InputDecoration(
                hintText: 'Ask MiniAI...',
                hintStyle: const TextStyle(color: Colors.grey),
                filled: true,
                fillColor: const Color(0xFFF7F8FC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 13,
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          GestureDetector(
            onTap: isLoading ? null : sendMessage,
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF5B5FEF), Color(0xFF8B5CF6)],
                ),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(
                Icons.arrow_upward_rounded,
                color: isLoading ? Colors.white54 : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
