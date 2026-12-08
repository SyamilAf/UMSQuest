import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../platform/external_link_io.dart' if (dart.library.js_interop) '../platform/external_link_web.dart';
import '../models/localized_text.dart';

/// Shows the Terms of Service and Privacy Policy, written by an admin in
/// the admin portal, with the small part of Markdown they need (the drafts
/// in docs/legal/ use only these):
///
/// - `# `, `## `, `### ` headings
/// - `- `, `* ` or `+ ` bullets (indent 2 spaces for a second level) and
///   `1. ` numbered items
/// - `**bold**` or `__bold__`
/// - `[text](https://...)` links and bare https:// addresses
/// - `[text](#heading-name)` links that scroll to a heading on the page:
///   the heading's text in lower case, spaces as hyphens, other marks
///   dropped ("## Versi Bahasa Melayu" is `#versi-bahasa-melayu`)
/// - a line of `---` as a divider
///
/// Everything else shows as plain text, so a document written as plain
/// text (before Markdown) still reads the same: each line break is kept,
/// and a blank line starts a new paragraph.
///
/// Pure Dart on purpose (no flutter_markdown), so Shorebird patches keep
/// working. Links open in a new tab on the web; the Android app can't
/// open them without a native plugin, so a tap copies the link instead.
class LegalMarkdown extends StatefulWidget {
  const LegalMarkdown({super.key, required this.text});

  final String text;

  @override
  State<LegalMarkdown> createState() => _LegalMarkdownState();
}

class _LegalMarkdownState extends State<LegalMarkdown> {
  late List<LegalBlock> _blocks;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _blocks = parseLegalMarkdown(widget.text);
  }

  @override
  void didUpdateWidget(LegalMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _blocks = parseLegalMarkdown(widget.text);
      _anchors.clear();
      _anchorOwners.clear();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _recognizerFor(String url) {
    final recognizer = TapGestureRecognizer()..onTap = () => _openLink(url);
    _recognizers.add(recognizer);
    return recognizer;
  }

  /// Each heading's key by its anchor name, for `#` links. Kept across
  /// builds so a link always finds the heading on screen now.
  final Map<String, GlobalKey> _anchors = {};

  /// Which block (by index) owns each anchor's key.
  final Map<String, int> _anchorOwners = {};

  void _openLink(String url) {
    if (url.startsWith('#')) {
      _scrollTo(url.substring(1));
      return;
    }
    if (openExternalLink(url)) return;
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('Link copied. Paste it into your browser to open it.', 'Pautan disalin. Tampalkannya ke dalam pelayar anda untuk membukanya.'))));
  }

  /// Scrolls the page so the heading named [anchor] is at the top.
  void _scrollTo(String anchor) {
    final target = _anchors[legalAnchorFor(anchor)]?.currentContext;
    if (target == null) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Scrollable.ensureVisible(
      target,
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = AppColors.of(context);
    final body = TextStyle(color: colors.textPrimary, fontSize: 14.5, height: 1.6);
    final link = TextStyle(color: colors.accentText, fontWeight: FontWeight.w700, decoration: TextDecoration.underline, decorationColor: colors.accentText);

    TextSpan inline(String text, TextStyle style) {
      return TextSpan(
        style: style,
        children: [
          for (final piece in parseInline(text))
            if (piece.url != null)
              TextSpan(
                text: piece.text,
                style: link.copyWith(fontWeight: piece.bold ? FontWeight.w900 : FontWeight.w700),
                recognizer: _recognizerFor(piece.url!),
              )
            else
              TextSpan(text: piece.text, style: piece.bold ? const TextStyle(fontWeight: FontWeight.w800) : null),
        ],
      );
    }

    final children = <Widget>[];
    for (var i = 0; i < _blocks.length; i++) {
      final block = _blocks[i];
      final first = i == 0;
      switch (block) {
        case LegalHeading(:final level, :final text):
          final size = switch (level) { 1 => 18.0, 2 => 16.0, _ => 14.5 };
          // The first heading of a name wins, like on a web page.
          final anchor = legalAnchorFor(text);
          final key = _anchors.containsKey(anchor) && _anchorOwners[anchor] != i ? null : (_anchors[anchor] ??= GlobalKey());
          if (key != null) _anchorOwners[anchor] = i;
          children.add(Padding(
            key: key,
            padding: EdgeInsets.only(top: first ? 0 : (level <= 2 ? 18 : 12), bottom: 6),
            child: Semantics(
              header: true,
              child: Text.rich(inline(text, body.copyWith(fontSize: size, fontWeight: FontWeight.w900, height: 1.35))),
            ),
          ));
        case LegalParagraph(:final text):
          children.add(Padding(
            padding: EdgeInsets.only(top: first ? 0 : 4, bottom: 6),
            child: Text.rich(inline(text, body)),
          ));
        case LegalListItem(:final marker, :final depth, :final text):
          children.add(Padding(
            padding: EdgeInsets.only(left: depth * 18.0, top: 2, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: marker == null ? 18 : 26,
                  child: marker == null
                      // A dot centred on the first line of text.
                      ? Padding(
                          padding: EdgeInsets.only(top: body.fontSize! * body.height! / 2 - 2.5, left: 3),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(color: colors.textSecondary, shape: BoxShape.circle),
                            ),
                          ),
                        )
                      : Text(marker, style: body.copyWith(color: colors.textSecondary, fontWeight: FontWeight.w800)),
                ),
                Expanded(child: Text.rich(inline(text, body))),
              ],
            ),
          ));
        case LegalRule():
          children.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, thickness: 1, color: colors.divider),
          ));
      }
    }

    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

// ---------------------------------------------------------------------------
// Parsing (kept apart from the widget so it can be checked on its own)
// ---------------------------------------------------------------------------

sealed class LegalBlock {
  const LegalBlock();
}

class LegalHeading extends LegalBlock {
  const LegalHeading(this.level, this.text);
  final int level;
  final String text;
}

class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text);
  final String text;
}

/// A list item: [marker] null for a bullet, '1.' for a numbered item.
class LegalListItem extends LegalBlock {
  const LegalListItem(this.marker, this.depth, this.text);
  final String? marker;
  final int depth;
  final String text;
}

class LegalRule extends LegalBlock {
  const LegalRule();
}

final _headingLine = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
final _bulletLine = RegExp(r'^(\s*)[-*+]\s+(.*)$');
final _numberedLine = RegExp(r'^(\s*)(\d{1,3})[.)]\s+(.*)$');
final _ruleLine = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');

List<LegalBlock> parseLegalMarkdown(String source) {
  final blocks = <LegalBlock>[];
  final paragraph = <String>[];
  LegalListItem? item;

  void flush() {
    if (paragraph.isNotEmpty) {
      blocks.add(LegalParagraph(paragraph.join('\n')));
      paragraph.clear();
    }
    if (item != null) {
      blocks.add(item!);
      item = null;
    }
  }

  for (final raw in source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    if (_ruleLine.hasMatch(line)) {
      flush();
      blocks.add(const LegalRule());
      continue;
    }
    final heading = _headingLine.firstMatch(line);
    if (heading != null) {
      flush();
      blocks.add(LegalHeading(heading.group(1)!.length, heading.group(2)!));
      continue;
    }
    final bullet = _bulletLine.firstMatch(line);
    final numbered = bullet == null ? _numberedLine.firstMatch(line) : null;
    if (bullet != null || numbered != null) {
      flush();
      final indent = (bullet ?? numbered)!.group(1)!.length;
      item = bullet != null
          ? LegalListItem(null, indent >= 2 ? 1 : 0, bullet.group(2)!)
          : LegalListItem('${numbered!.group(2)}.', indent >= 2 ? 1 : 0, numbered.group(3)!);
      continue;
    }
    // An indented line right under a list item continues that item.
    final current = item;
    if (current != null && raw.startsWith('  ')) {
      item = LegalListItem(current.marker, current.depth, '${current.text} ${line.trim()}');
      continue;
    }
    if (current != null) flush();
    paragraph.add(line);
  }
  flush();
  return blocks;
}

/// One run of inline text: bold or not, and a link's address.
class InlinePiece {
  const InlinePiece(this.text, {this.bold = false, this.url});
  final String text;
  final bool bold;
  final String? url;
}

final _inlineToken = RegExp(
  r'\*\*(.+?)\*\*' // **bold**
  r'|__(.+?)__' // __bold__
  r'|\[([^\]]+)\]\((https?://[^)\s]+|#[^)\s]+)\)' // [text](url) or [text](#heading)
  r'''|(https?://[^\s<>()\[\]]*[^\s<>()\[\].,;:!?'"])''', // bare address
);

List<InlinePiece> parseInline(String text, {bool bold = false}) {
  final pieces = <InlinePiece>[];
  var at = 0;
  for (final match in _inlineToken.allMatches(text)) {
    if (match.start > at) pieces.add(InlinePiece(_unescape(text.substring(at, match.start)), bold: bold));
    final strong = match.group(1) ?? match.group(2);
    if (strong != null) {
      pieces.addAll(parseInline(strong, bold: true));
    } else if (match.group(3) != null) {
      pieces.add(InlinePiece(_unescape(match.group(3)!), bold: bold, url: match.group(4)));
    } else {
      pieces.add(InlinePiece(match.group(5)!, bold: bold, url: match.group(5)));
    }
    at = match.end;
  }
  if (at < text.length) pieces.add(InlinePiece(_unescape(text.substring(at)), bold: bold));
  return pieces;
}

/// `\*` shows as `*` (and the same for the other marks).
String _unescape(String text) => text.replaceAllMapped(RegExp(r'\\([\\*_\[\]()#+\-.!`])'), (m) => m.group(1)!);

/// A heading's anchor name, as `#` links write it: lower case, spaces as
/// hyphens, anything but letters, digits and hyphens dropped
/// ("1. Who we are" is "1-who-we-are").
String legalAnchorFor(String heading) {
  final shown = parseInline(heading).map((p) => p.text).join();
  return shown
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
      .trim()
      .replaceAll(RegExp(r'[\s-]+'), '-');
}
