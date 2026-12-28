import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai/chat_failure.dart';
import '../ai/connection.dart';
import '../look/neon.dart';
import 'going.dart';
import 'scope.dart';

/// Where the person enters a Gemini key or the address of their backend.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final Connection _now = context.assistant.connection;
  late final Connection _build = context.assistant.build;
  late final _key = TextEditingController(text: _now.geminiKey);
  late final _address = TextEditingController(text: _now.backendAddress);
  late final _token = TextEditingController(text: _now.backendToken);
  late bool _backendOpen = _now.hasBackend;
  bool _busy = false;
  String? _keyProblem;
  String? _backendProblem;

  /// Set when a check failed for a reason that may pass, like no internet.
  bool _mayStillWork = false;

  static final _keyPage = Uri.parse('https://aistudio.google.com/apikey');

  @override
  void dispose() {
    _key.dispose();
    _address.dispose();
    _token.dispose();
    super.dispose();
  }

  void _clearProblems() {
    if (_keyProblem == null && _backendProblem == null) return;
    setState(() {
      _keyProblem = _backendProblem = null;
      _mayStillWork = false;
    });
  }

  Future<void> _save() async {
    final assistant = context.assistant;
    final typed = Connection(
      geminiKey: _key.text.trim(),
      backendAddress: _address.text.trim(),
      backendToken: _token.text.trim(),
    );
    if (!_mayStillWork) {
      _clearProblems();
      if (!typed.isReady) {
        setState(() => _keyProblem = 'Paste your key here first.');
        return;
      }
      final address = Uri.tryParse(typed.backendAddress);
      if (typed.hasBackend &&
          (address == null ||
              address.host.isEmpty ||
              !address.isScheme('https') && !address.isScheme('http'))) {
        setState(
          () => _backendProblem = 'Enter the whole address, with https://',
        );
        return;
      }
      setState(() => _busy = true);
      ChatFailure? keyFailure;
      ChatFailure? backendFailure;
      if (typed.hasGemini) {
        try {
          await assistant.checkGemini(typed.geminiKey);
        } on ChatFailure catch (failure) {
          keyFailure = failure;
        }
      }
      if (typed.hasBackend) {
        try {
          await assistant.checkBackend(
            typed.backendAddress,
            typed.backendToken,
          );
        } on ChatFailure catch (failure) {
          backendFailure = failure;
        }
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _keyProblem = keyFailure?.problem.message;
        _backendProblem = switch (backendFailure) {
          null => null,
          ChatFailure(problem: ChatProblem.offline) =>
            'Nothing answered at that address.',
          final failure => failure.detail,
        };
        _mayStillWork =
            keyFailure?.problem != ChatProblem.badKey &&
            (keyFailure != null || backendFailure != null);
      });
      if (keyFailure != null || backendFailure != null) return;
    }
    await assistant.connect(typed);
    if (mounted) goBack(context);
  }

  @override
  Widget build(BuildContext context) => NeonPage(
    child: Column(
      children: [
        const TopBar(title: 'Connect your robot'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
            children: [
              const Text('Give your robot a brain', style: Neon.heading),
              const SizedBox(height: 12),
              const Text(
                'UltraGBT thinks with Google Gemini. Make a free key in Google '
                'AI Studio, copy it and paste it here.',
                style: TextStyle(fontSize: 16, height: 1.5, color: Neon.muted),
              ),
              const SizedBox(height: 24),
              _Field(
                label: 'Gemini API key',
                controller: _key,
                secret: true,
                fixed: _build.hasGemini,
                problem: _keyProblem,
                onChanged: _clearProblems,
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => openLink(context, _keyPage),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Get a free key'),
                ),
              ),
              const SizedBox(height: 12),
              _BackendHeader(
                open: _backendOpen,
                onTap: () => setState(() => _backendOpen = !_backendOpen),
              ),
              if (_backendOpen) ...[
                const SizedBox(height: 14),
                _Field(
                  label: 'Backend address',
                  hint: 'https://',
                  controller: _address,
                  fixed: _build.hasBackend,
                  problem: _backendProblem,
                  onChanged: _clearProblems,
                ),
                const SizedBox(height: 16),
                _Field(
                  label: 'App token, if your backend has one',
                  controller: _token,
                  secret: true,
                  fixed: _build.hasBackend,
                  onChanged: _clearProblems,
                ),
              ],
              const SizedBox(height: 28),
              PillButton(
                label: _mayStillWork ? 'Save anyway' : 'Save',
                busy: _busy,
                onPressed: _save,
              ),
              const SizedBox(height: 18),
              const Text(
                'Saved only on this device. The key is sent only to Google, '
                'and the token only to your backend.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.5, color: Neon.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _BackendHeader extends StatelessWidget {
  const _BackendHeader({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      onTap: onTap,
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  'My own backend',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  'For OpenAI, open-source models and web search',
                  style: TextStyle(fontSize: 13.5, color: Neon.muted),
                ),
              ],
            ),
          ),
          Icon(
            open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            color: Neon.orchid,
          ),
        ],
      ),
    ),
  );
}

class _Field extends StatefulWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.hint,
    this.problem,
    this.secret = false,
    this.fixed = false,
  });

  final String label;
  final String? hint;
  final String? problem;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool secret;

  /// Set with `--dart-define`, so it can't be changed here.
  final bool fixed;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late bool _hidden = widget.secret;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color colour) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: colour),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            enabled: !widget.fixed,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: widget.secret
                ? TextInputType.visiblePassword
                : TextInputType.url,
            onChanged: (_) => widget.onChanged(),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0x99090728),
              hintText: widget.hint,
              hintStyle: const TextStyle(color: Neon.muted),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 17,
              ),
              helperText: widget.fixed ? 'Set when the app was built' : null,
              errorText: widget.problem,
              errorMaxLines: 4,
              enabledBorder: edge(const Color(0x55CFC6FF)),
              disabledBorder: edge(const Color(0x22CFC6FF)),
              focusedBorder: edge(Neon.cyan),
              errorBorder: edge(Neon.danger),
              focusedErrorBorder: edge(Neon.danger),
              suffixIcon: !widget.secret || widget.fixed
                  ? null
                  : IconButton(
                      tooltip: _hidden ? 'Show' : 'Hide',
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        color: Neon.muted,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens web links only. An answer could contain a link that starts something
/// else on the phone.
Future<void> openLink(BuildContext context, Uri? link) async {
  var opened = false;
  if (link != null && (link.isScheme('https') || link.isScheme('http'))) {
    try {
      opened = await launchUrl(link, mode: LaunchMode.externalApplication);
    } on Object catch (error) {
      debugPrint('Could not open $link: $error');
    }
  }
  if (!opened && context.mounted) showNote(context, 'I can’t open that link.');
}
