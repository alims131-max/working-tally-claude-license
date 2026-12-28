import 'package:material_ui/material_ui.dart';

import '../look/neon.dart';
import '../models.dart';
import 'chat_page.dart';
import 'home_page.dart';
import 'scope.dart';

/// Every saved chat, newest first.
class ChatsPage extends StatelessWidget {
  const ChatsPage({super.key});

  Future<void> _delete(BuildContext context, Chat chat) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this chat?'),
        content: Text('“${chat.title}” and its files will be gone for good.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Neon.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure == true && context.mounted) await context.assistant.delete(chat);
  }

  @override
  Widget build(BuildContext context) {
    final chats = context.watchAssistant().chats;
    return NeonPage(
      child: Column(
        children: [
          const TopBar(title: 'Your chats'),
          Expanded(
            child: chats.isEmpty
                ? const Center(
                    child: Text(
                      'No chats yet',
                      style: TextStyle(color: Neon.muted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                    itemCount: chats.length,
                    itemBuilder: (context, index) {
                      final chat = chats[index];
                      return PromptRow.chat(
                        chat,
                        detail: _when(context, chat.updatedAt),
                        onTap: () => ChatPage.open(context, chat: chat),
                        onDelete: () => _delete(context, chat),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static String _when(BuildContext context, DateTime time) {
    final words = MaterialLocalizations.of(context);
    return DateUtils.isSameDay(time, DateTime.now())
        ? words.formatTimeOfDay(TimeOfDay.fromDateTime(time))
        : words.formatMediumDate(time);
  }
}
