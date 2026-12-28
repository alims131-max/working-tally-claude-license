import 'package:material_ui/material_ui.dart';

import '../ai/connection.dart';
import '../look/neon.dart';
import 'connect_page.dart';
import 'going.dart';
import 'scope.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final connection = assistant.connection;
    return NeonPage(
      child: Column(
        children: [
          const TopBar(title: 'Settings'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                const _Heading('Who answers'),
                Glass(
                  child: RadioGroup(
                    groupValue: assistant.brain,
                    onChanged: (brain) => assistant.choose(brain!),
                    child: Column(
                      children: [
                        for (final brain in Brain.values)
                          RadioListTile(
                            value: brain,
                            enabled: connection.allows(brain),
                            title: Text(brain.label),
                            subtitle: Text(
                              connection.allows(brain)
                                  ? brain.description
                                  : 'Not connected yet',
                              style: const TextStyle(color: Neon.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Glass(
                  child: ListTile(
                    leading: const Icon(Icons.key_rounded, color: Neon.orchid),
                    title: const Text('Keys and backend'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => goTo(context, const ConnectPage()),
                  ),
                ),
                const _Heading('Voice'),
                Glass(
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: assistant.readAloud,
                        onChanged: assistant.setReadAloud,
                        title: const Text('Read answers aloud'),
                        subtitle: const Text(
                          'In written chats too',
                          style: TextStyle(color: Neon.muted),
                        ),
                      ),
                      SwitchListTile(
                        value: assistant.robotVoice,
                        onChanged: assistant.setRobotVoice,
                        title: const Text('Robot voice'),
                        subtitle: const Text(
                          'Higher and livelier than your phone’s own voice',
                          style: TextStyle(color: Neon.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                const _Heading('About'),
                Glass(
                  child: ListTile(
                    leading: const Icon(
                      Icons.description_rounded,
                      color: Neon.orchid,
                    ),
                    title: const Text('Licences'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'UltraGBT',
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 18, 8, 0),
                  child: Text(
                    'UltraGBT is an AI and can be wrong. Check anything '
                    'important.',
                    style: TextStyle(height: 1.5, color: Neon.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 22, 8, 10),
    child: Semantics(
      header: true,
      child: Text(
        words,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
