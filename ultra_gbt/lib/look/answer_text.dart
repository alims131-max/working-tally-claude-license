import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import 'neon.dart';

/// An answer, with its Markdown laid out.
class AnswerText extends StatelessWidget {
  const AnswerText(this.text, {super.key, required this.onLink});

  final String text;
  final ValueChanged<Uri?> onLink;

  static const _body = TextStyle(fontSize: 16, height: 1.55, color: Neon.ink);
  static const _code = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontSize: 13.5,
    height: 1.55,
    color: Color(0xFFD9F6FF),
  );

  static TextStyle _heading(double size) =>
      Neon.heading.copyWith(fontSize: size, height: 1.35);

  static final _style = MarkdownStyleSheet(
    p: _body,
    a: _body.copyWith(
      color: Neon.cyan,
      decoration: TextDecoration.underline,
      decorationColor: Neon.cyan,
    ),
    strong: const TextStyle(fontWeight: FontWeight.w700),
    em: const TextStyle(fontStyle: FontStyle.italic),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    h1: _heading(23),
    h2: _heading(21),
    h3: _heading(19),
    h4: _heading(17),
    h5: _heading(16),
    h6: _heading(16),
    h1Padding: const EdgeInsets.only(top: 6),
    h2Padding: const EdgeInsets.only(top: 6),
    h3Padding: const EdgeInsets.only(top: 4),
    blockSpacing: 12,
    listIndent: 24,
    listBullet: _body.copyWith(color: Neon.orchid),
    code: _code.copyWith(backgroundColor: const Color(0x338B5CFF)),
    codeblockPadding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
    codeblockDecoration: const BoxDecoration(),
    blockquote: _body.copyWith(color: Neon.muted),
    blockquotePadding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
    blockquoteDecoration: const BoxDecoration(
      border: Border(left: BorderSide(color: Neon.violet, width: 3)),
    ),
    tableHead: const TextStyle(fontWeight: FontWeight.w700),
    tableHeadAlign: TextAlign.left,
    tableBody: const TextStyle(fontSize: 15, height: 1.45),
    tableBorder: TableBorder.all(color: const Color(0x40CFC6FF)),
    tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    tableColumnWidth: const IntrinsicColumnWidth(),
    horizontalRuleDecoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0x40CFC6FF))),
    ),
  );

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: MarkdownBody(
      data: text,
      styleSheet: _style,
      onTapLink: (text, href, title) => onLink(Uri.tryParse(href ?? '')),
      // Never load pictures from the web: a PDF with hidden instructions could
      // make an answer ask for one whose address carries off private words.
      imageBuilder: (uri, title, alt) => Text(alt ?? '', style: _body),
      builders: {'pre': _CodeBlock()},
      syntaxHighlighter: _CodeColours(),
    ),
  );
}

/// Colours comments, strings, numbers and the words most languages share.
class _CodeColours extends SyntaxHighlighter {
  static final _parts = RegExp(
    r'(?<comment>//.*|/\*[\s\S]*?\*/|(?<=^|\s)#(?!include|define|[0-9a-fA-F]{3,8}\b).*|<!--[\s\S]*?-->)'
    r'|(?<string>"(?:\\.|[^"\\\n])*"|'
    r"'(?:\\.|[^'\\\n])*'|"
    r'`(?:\\.|[^`\\])*`)'
    r'|(?<number>\b(?:0x[0-9a-fA-F]+|\d+(?:\.\d+)?)\b)'
    r'|(?<word>\b(?:abstract|and|as|async|await|bool|boolean|break|case|catch'
    r'|char|class|const|continue|def|default|del|do|double|elif|else|enum'
    r'|except|export|extends|false|False|final|finally|float|fn|for|from|func'
    r'|function|if|implements|import|in|int|interface|is|lambda|let|long|match'
    r'|mut|new|nil|None|not|null|or|package|pass|private|protected|public'
    r'|raise|required|return|static|string|String|struct|super|switch|this'
    r'|throw|true|True|try|type|typeof|undefined|use|using|val|var|void|while'
    r'|with|yield|SELECT|FROM|WHERE|INSERT|UPDATE|DELETE|INTO|VALUES|JOIN)\b)',
    multiLine: true,
  );

  @override
  TextSpan format(String source) {
    final spans = <TextSpan>[];
    var done = 0;
    for (final part in _parts.allMatches(source)) {
      spans.add(TextSpan(text: source.substring(done, part.start)));
      final colour = part.namedGroup('comment') != null
          ? const Color(0xFF9E98D6)
          : part.namedGroup('string') != null
          ? const Color(0xFFFFB3E6)
          : part.namedGroup('number') != null
          ? const Color(0xFFFFD08A)
          : const Color(0xFFB9A2FF);
      spans.add(
        TextSpan(
          text: part[0],
          style: TextStyle(color: colour),
        ),
      );
      done = part.end;
    }
    spans.add(TextSpan(text: source.substring(done)));
    return TextSpan(style: AnswerText._code, children: spans);
  }
}

/// Puts a frame round code, with its language and a button to copy it.
class _CodeBlock extends MarkdownElementBuilder {
  @override
  Widget? wrapBlockWidget(
    BuildContext context,
    md.Element element,
    Widget child,
  ) {
    final code = element.textContent.trimRight();
    final language = switch (element.children) {
      [final md.Element inner, ...] => inner.attributes['class']?.replaceFirst(
        'language-',
        '',
      ),
      _ => null,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xCC050420),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x4035E0FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    language ?? 'code',
                    style: const TextStyle(fontSize: 13, color: Neon.muted),
                  ),
                ),
                CopyButton(text: code, label: 'Copy code'),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class CopyButton extends StatelessWidget {
  const CopyButton({super.key, required this.text, required this.label});

  final String text;
  final String label;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: () async {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) showNote(context, 'Copied');
    },
    icon: const Icon(Icons.copy_rounded, size: 19, color: Neon.muted),
  );
}
