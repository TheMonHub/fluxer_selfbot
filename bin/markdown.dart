import 'package:dapper/dapper.dart';

String buildMarkdownTable({
  required List<String> headers,
  required List<List<String>> rows,
}) {
  final buffer = StringBuffer();

  buffer.writeln('| ${headers.join(' | ')} |');

  final separators = List.filled(headers.length, '---');
  buffer.writeln('| ${separators.join(' | ')} |');

  for (final row in rows) {
    final sanitized = row.map((cell) => cell.replaceAll('|', r'\|'));
    buffer.writeln('| ${sanitized.join(' | ')} |');
  }

  return formatMarkdown(buffer.toString());
}
