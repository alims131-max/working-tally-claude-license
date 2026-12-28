import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ai/assistant.dart';
import 'device/attachment_files.dart';
import 'device/picking.dart';
import 'device/storage.dart';
import 'device/voice.dart';
import 'look/neon.dart';
import 'pages/home_page.dart';
import 'pages/scope.dart';
import 'pages/welcome_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicences);
  // The backdrop runs on behind the phone's own bars.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  final assistant = Assistant(
    storage: AppStorage(files: AttachmentFiles.onDevice()),
    voice: DeviceVoice(),
    ear: DeviceEar(),
  );
  await assistant.load();
  runApp(UltraGbtApp(assistant: assistant, picking: const DeviceFilePicking()));
}

Stream<LicenseEntry> _fontLicences() async* {
  for (final (font, file) in const [
    ('Mulish', 'Mulish'),
    ('Noto Serif', 'NotoSerif'),
    ('JetBrains Mono', 'JetBrainsMono'),
  ]) {
    yield LicenseEntryWithLineBreaks([
      font,
    ], await rootBundle.loadString('assets/fonts/$file-OFL.txt'));
  }
}

class UltraGbtApp extends StatefulWidget {
  const UltraGbtApp({
    super.key,
    required this.assistant,
    required this.picking,
  });

  final Assistant assistant;
  final FilePicking picking;

  @override
  State<UltraGbtApp> createState() => _UltraGbtAppState();
}

class _UltraGbtAppState extends State<UltraGbtApp> {
  /// Goes quiet when the person leaves the app.
  late final _lifecycle = AppLifecycleListener(onHide: widget.assistant.hush);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UltraGbtScope(
    assistant: widget.assistant,
    picking: widget.picking,
    child: MaterialApp(
      title: 'UltraGBT',
      theme: Neon.theme,
      debugShowCheckedModeBanner: false,
      home: const _FirstPage(),
    ),
  );
}

class _FirstPage extends StatelessWidget {
  const _FirstPage();

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    return assistant.welcomed && assistant.connection.isReady
        ? const HomePage()
        : const WelcomePage();
  }
}
