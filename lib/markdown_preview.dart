/// 编辑器实时预览使用的轻量 Markdown 子集转换。
///
/// 先对原始文本做 HTML 转义，再生成有限的排版标签；链接仅允许 http(s) 与站内相对路径，
/// 避免预览区执行用户输入中的原始 HTML 或脚本协议。
String markdownToPreviewHtml(String markdown) {
  final trimmed = markdown.trimRight();
  if (trimmed.trim().isEmpty) {
    return '<p>在这里输入内容后，可以实时查看标题、列表、引用和代码的排版效果。</p>';
  }

  final lines = trimmed.split('\n');
  final out = StringBuffer();
  var inFence = false;
  var fenceBuffer = StringBuffer();
  var listKind = '';

  void closeList() {
    if (listKind.isNotEmpty) {
      out.write('</$listKind>');
      listKind = '';
    }
  }

  void openList(String kind) {
    if (listKind == kind) return;
    closeList();
    out.write('<$kind>');
    listKind = kind;
  }

  for (final line in lines) {
    final fence = line.trimLeft().startsWith('```');
    if (fence) {
      if (inFence) {
        out.write('<pre><code>${_escape(fenceBuffer.toString())}</code></pre>');
        fenceBuffer = StringBuffer();
        inFence = false;
      } else {
        closeList();
        inFence = true;
      }
      continue;
    }
    if (inFence) {
      fenceBuffer.write('$line\n');
      continue;
    }

    final heading = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line);
    if (heading != null) {
      closeList();
      final level = heading.group(1)!.length;
      final tag = level == 1 ? 'h2' : (level == 2 ? 'h3' : 'h4');
      out.write('<$tag>${_inline(heading.group(2)!)}</$tag>');
      continue;
    }
    final quote = RegExp(r'^>\s?(.*)$').firstMatch(line);
    if (quote != null) {
      closeList();
      out.write('<blockquote>${_inline(quote.group(1)!)}</blockquote>');
      continue;
    }
    final bullet = RegExp(r'^\s*[-*]\s+(.+)$').firstMatch(line);
    if (bullet != null) {
      openList('ul');
      out.write('<li>${_inline(bullet.group(1)!)}</li>');
      continue;
    }
    final ordered = RegExp(r'^\s*\d+[.、]\s*(.+)$').firstMatch(line);
    if (ordered != null) {
      openList('ol');
      out.write('<li>${_inline(ordered.group(1)!)}</li>');
      continue;
    }
    if (line.trim().isEmpty) {
      closeList();
      continue;
    }
    closeList();
    out.write('<p>${_inline(line)}</p>');
  }
  if (inFence && fenceBuffer.isNotEmpty) {
    out.write('<pre><code>${_escape(fenceBuffer.toString())}</code></pre>');
  }
  closeList();
  return out.toString();
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _inline(String raw) {
  final codeSpans = <String>[];
  var text = _escape(raw).replaceAllMapped(RegExp(r'`([^`]+)`'), (match) {
    codeSpans.add('<code>${match.group(1)}</code>');
    return '\u0000${codeSpans.length - 1}\u0000';
  });
  text = text.replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)\s]+)\)'), (match) {
    final label = match.group(1)!;
    final href = match.group(2)!;
    final uri = Uri.tryParse(href);
    final safe =
        uri != null &&
        (uri.scheme == 'https' ||
            uri.scheme == 'http' ||
            (!uri.hasScheme && href.startsWith('/')));
    return safe ? '<a href="$href">$label</a>' : label;
  });
  text = text
      .replaceAllMapped(
        RegExp(r'\*\*([^*]+)\*\*'),
        (m) => '<strong>${m.group(1)}</strong>',
      )
      .replaceAllMapped(
        RegExp(r'\*([^*]+)\*'),
        (m) => '<em>${m.group(1)}</em>',
      );
  for (var i = 0; i < codeSpans.length; i++) {
    text = text.replaceAll('\u0000$i\u0000', codeSpans[i]);
  }
  return text;
}
