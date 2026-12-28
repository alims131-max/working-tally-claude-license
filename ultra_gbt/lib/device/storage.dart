import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai/connection.dart';
import '../models.dart';
import 'attachment_files.dart';

typedef Settings = ({
  Connection connection,
  Brain brain,
  bool readAloud,
  bool robotVoice,
  bool welcomed,
});

/// Keeps chats, keys and settings on this device.
class AppStorage {
  AppStorage({required this.files});

  final AttachmentFiles files;
  final _prefs = SharedPreferencesAsync();

  static const _chatPrefix = 'chat.';

  Future<Settings> readSettings() async {
    final brain = await _prefs.getString('brain');
    return (
      connection: Connection(
        geminiKey: await _prefs.getString('gemini_key') ?? '',
        backendAddress: await _prefs.getString('backend_address') ?? '',
        backendToken: await _prefs.getString('backend_token') ?? '',
      ),
      brain: Brain.values.asNameMap()[brain] ?? Brain.gemini,
      readAloud: await _prefs.getBool('read_aloud') ?? false,
      robotVoice: await _prefs.getBool('robot_voice') ?? true,
      welcomed: await _prefs.getBool('welcomed') ?? false,
    );
  }

  Future<void> writeSettings(Settings settings) async {
    final connection = settings.connection;
    await _prefs.setString('gemini_key', connection.geminiKey);
    await _prefs.setString('backend_address', connection.backendAddress);
    await _prefs.setString('backend_token', connection.backendToken);
    await _prefs.setString('brain', settings.brain.name);
    await _prefs.setBool('read_aloud', settings.readAloud);
    await _prefs.setBool('robot_voice', settings.robotVoice);
    await _prefs.setBool('welcomed', settings.welcomed);
  }

  Future<List<Chat>> readChats() async {
    final saved = await _prefs.getAll();
    final chats = <Chat>[];
    for (final MapEntry(:key, :value) in saved.entries) {
      if (!key.startsWith(_chatPrefix) || value is! String) continue;
      try {
        chats.add(Chat.fromJson(jsonDecode(value) as Map<String, Object?>));
      } on Object catch (error) {
        // One damaged chat must not stop the app from opening.
        debugPrint('Skipped $key, which could not be read: $error');
      }
    }
    return chats;
  }

  Future<void> writeChat(Chat chat) =>
      _prefs.setString('$_chatPrefix${chat.id}', jsonEncode(chat.toJson()));

  Future<void> deleteChat(Chat chat) async {
    await _prefs.remove('$_chatPrefix${chat.id}');
    for (final attachment in chat.attachments) {
      await files.delete(attachment.id);
    }
  }
}
