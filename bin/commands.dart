import 'dart:math';

import 'package:args/args.dart';
import 'package:dio/dio.dart';
import 'package:fluxer_dart/export.dart';
import 'package:fluxer_selfbot/src/version.dart';
import 'package:human_readable_formats/human_readable_formats.dart';

import 'fluxer_selfbot.dart';
import 'handle_commands.dart';
import 'markdown.dart';

Future<void> pingCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  Future<int> measureLatency(Future<void> Function() task) async {
    final stopwatch = Stopwatch()..start();
    await task();
    stopwatch.stop();
    return stopwatch.elapsedMilliseconds;
  }

  final [apiMs, gatewayMs] = await Future.wait([
    measureLatency(() => client.users.getCurrentUser()),
    measureLatency(() => gateway.verifyLiveness()),
  ]);

  final table = buildMarkdownTable(
    headers: ['Endpoint', 'Ping'],
    rows: [
      ['API', '${apiMs}ms'],
      ['Gateway', '${gatewayMs}ms'],
    ],
  );

  await editCommandMessage(message, client, '## 🏓 Pong!\n\n$table');
}

Future<void> helloCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final String name = args.isEmpty ? 'World' : args.join(' ');
  Future<int> measureLatency(Future<void> Function() task) async {
    final stopwatch = Stopwatch()..start();
    await task();
    stopwatch.stop();
    return stopwatch.elapsedMilliseconds;
  }

  final [apiMs, gatewayMs] = await Future.wait([
    measureLatency(() => client.users.getCurrentUser()),
    measureLatency(() => gateway.verifyLiveness()),
  ]);

  final table = buildMarkdownTable(
    headers: ['Endpoint', 'Ping'],
    rows: [
      ['API', '${apiMs}ms'],
      ['Gateway', '${gatewayMs}ms'],
    ],
  );

  await editCommandMessage(message, client, '## 🏓 Pong!\n\n$table');

  await editCommandMessage(message, client, 'Hello, $name!');
}

Future<void> helpCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final buffer = StringBuffer();

  buffer.writeln('## Available commands:');
  for (final command in commands) {
    buffer.writeln('- **${command.name}** - ${command.description}');

    if (command.aliases.isNotEmpty) {
      buffer.writeln('  - **Aliases** - ${command.aliases.join(', ')}');
    }
  }

  await editCommandMessage(message, client, buffer.toString());
}

Future<void> versionCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  await editCommandMessage(message, client, '`$packageVersion`');
}

Future<void> uptimeCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  await editCommandMessage(
    message,
    client,
    humanizeDuration(appUptimeStopwatch.elapsed),
  );
}

Future<void> timestampCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  await editCommandMessage(
    message,
    client,
    '`${DateTime.timestamp().millisecondsSinceEpoch}`',
  );
}

Future<void> coinflipCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final int count = args.isEmpty ? 1 : int.tryParse(args.first) ?? 0;

  if (args.length > 1 || count < 1 || count > 100) {
    await editCommandMessage(
      message,
      client,
      '## Usage\n'
      '`${commandPrefix}coinflip [count]`\n'
      '## Parameters\n'
      '- `count`: Number of coin flips (1–100).`,',
    );
    return;
  }

  final results = List.generate(
    count,
    (_) => _random.nextBool() ? 'Heads' : 'Tails',
  );

  final heads = results.where((result) => result == 'Heads').length;
  final tails = count - heads;

  final output = StringBuffer();

  output.writeAll(results, ", ");

  output.write('\n**Heads:** $heads | **Tails:** $tails');

  await editCommandMessage(message, client, output.toString());
}

final Random _random = Random.secure();

Future<void> diceCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const usage =
      '## Usage\n'
      '`${commandPrefix}dice <notation...>`\n'
      '## Parameters\n'
      '- `notation`: One or more dice notations in the format `NdS`.\n'
      '  - Dice count (`N`): 1–100 (defaults to 1 if omitted).\n'
      '  - Dice sides (`S`): 2–1,000,000.\n';

  if (args.isEmpty) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final results = <String>[];

  for (final argument in args) {
    final match = RegExp(
      r'^(\d*)d(\d+)$',
      caseSensitive: false,
    ).firstMatch(argument);

    if (match == null) {
      await editCommandMessage(message, client, usage);
      return;
    }

    final count = match.group(1)!.isEmpty
        ? 1
        : int.tryParse(match.group(1)!) ?? 0;

    final sides = int.tryParse(match.group(2)!) ?? 0;

    if (count < 1 || count > 100) {
      await editCommandMessage(message, client, usage);
      return;
    }

    if (sides < 2 || sides > 1000000) {
      await editCommandMessage(message, client, usage);
      return;
    }

    final rolls = List.generate(count, (_) => _random.nextInt(sides) + 1);

    final total = rolls.reduce((a, b) => a + b);

    results.add(
      '## ${count}d$sides\n'
      '${rolls.join(', ')}\n'
      '**Total: $total**',
    );
  }

  await editCommandMessage(message, client, results.join('\n'));
}

Future<void> convertCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const String usage =
      '## Usage\n'
      '`${commandPrefix}convert <value> <from> <to>`\n'
      '## Parameters\n'
      '- `value`: The numeric value to convert.\n'
      '- `from`: The unit to convert from.\n'
      '- `to`: The unit to convert to.\n'
      '## Supported Units\n'
      '- **Length:** `km`, `mi`, `m`, `ft`, `cm`, `in`\n'
      '- **Weight:** `kg`, `lb`, `g`, `mg`\n'
      '- **Temperature:** `c`, `f`';

  if (args.length != 3) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final value = double.tryParse(args[0]);
  final from = args[1].toLowerCase();
  final to = args[2].toLowerCase();

  if (value == null || !value.isFinite) {
    await editCommandMessage(message, client, usage);
    return;
  }

  const Map<String, String> dimensions = {
    'km': 'length',
    'mi': 'length',
    'm': 'length',
    'ft': 'length',
    'cm': 'length',
    'in': 'length',
    'kg': 'mass',
    'lb': 'mass',
    'g': 'mass',
    'mg': 'mass',
    'c': 'temperature',
    'f': 'temperature',
  };

  const Map<String, double> factors = {
    'km': 1000,
    'mi': 1609.344,
    'm': 1,
    'ft': 0.3048,
    'cm': 0.01,
    'in': 0.0254,
    'kg': 1,
    'lb': 0.45359237,
    'g': 0.001,
    'mg': 0.000001,
  };

  if (!dimensions.containsKey(from) || !dimensions.containsKey(to)) {
    await editCommandMessage(message, client, usage);
    return;
  }

  if (dimensions[from] != dimensions[to]) {
    await editCommandMessage(message, client, usage);
    return;
  }

  late final double result;

  if (from == 'c' && to == 'f') {
    result = (value * 9 / 5) + 32;
  } else if (from == 'f' && to == 'c') {
    result = (value - 32) * 5 / 9;
  } else if (from == to) {
    result = value;
  } else {
    result = value * factors[from]! / factors[to]!;
  }

  await editCommandMessage(
    message,
    client,
    '$value $from = ${double.parse(result.toStringAsFixed(6))} $to',
  );
}

Future<void> calcCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const String usage =
      '## Usage\n'
      '`${commandPrefix}calc <expression>`\n'
      '## Parameters\n'
      '- `expression`: A mathematical expression to evaluate.\n'
      '  - Supports arithmetic operators, parentheses, and decimals.\n'
      '  - Use `+`, `-`, `*`, and `/` for basic operations.';
  if (args.isEmpty) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final expression = args.join(' ');

  try {
    final result = _Calculator(expression).evaluate();

    await editCommandMessage(
      message,
      client,
      '$expression = **${result.toString().replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')}**',
    );
  } catch (e) {
    await editCommandMessage(message, client, '$e\n$usage');
  }
}

class _Calculator {
  final List<String> tokens;
  int index = 0;

  _Calculator(String expression)
    : tokens = RegExp(r'\d+(?:\.\d+)?|[+\-*/%^()]')
          .allMatches(expression)
          .map((match) => match.group(0)!)
          .toList() {
    if (tokens.join() != expression.replaceAll(RegExp(r'\s+'), '')) {
      throw const FormatException('Invalid expression.');
    }
  }

  double evaluate() {
    final result = _parseExpression();

    if (index != tokens.length || !result.isFinite) {
      throw const FormatException('Invalid expression.');
    }

    return result;
  }

  double _parseExpression() {
    double value = _parseTerm();

    while (_match('+') || _match('-')) {
      final operator = tokens[index - 1];
      final right = _parseTerm();

      value = operator == '+' ? value + right : value - right;
    }

    return value;
  }

  double _parseTerm() {
    double value = _parsePower();

    while (_match('*') || _match('/') || _match('%')) {
      final operator = tokens[index - 1];
      final right = _parsePower();

      if ((operator == '/' || operator == '%') && right == 0) {
        throw const FormatException('Division by zero.');
      }

      switch (operator) {
        case '*':
          value *= right;
        case '/':
          value /= right;
        case '%':
          value %= right;
      }
    }

    return value;
  }

  double _parsePower() {
    final value = _parseUnary();

    if (_match('^')) {
      return _power(value, _parsePower());
    }

    return value;
  }

  double _parseUnary() {
    if (_match('-')) return -_parseUnary();
    if (_match('+')) return _parseUnary();

    return _parsePrimary();
  }

  double _parsePrimary() {
    if (_match('(')) {
      final value = _parseExpression();

      if (!_match(')')) {
        throw const FormatException('Missing closing parenthesis.');
      }

      return value;
    }

    if (index >= tokens.length) {
      throw const FormatException('Unexpected end of expression.');
    }

    final value = double.tryParse(tokens[index]);

    if (value == null) {
      throw const FormatException('Invalid number.');
    }

    index++;
    return value;
  }

  bool _match(String token) {
    if (index >= tokens.length || tokens[index] != token) {
      return false;
    }

    index++;
    return true;
  }

  double _power(double base, double exponent) {
    if (exponent != exponent.truncateToDouble()) {
      throw const FormatException('Only integer exponents are supported.');
    }

    if (exponent.abs() > 1000) {
      throw const FormatException('Exponent is too large.');
    }

    return _integerPower(base, exponent.toInt());
  }

  double _integerPower(double base, int exponent) {
    if (exponent < 0) {
      if (base == 0) {
        throw const FormatException('Division by zero.');
      }

      return 1 / _integerPower(base, -exponent);
    }

    double result = 1;
    double factor = base;
    int power = exponent;

    while (power > 0) {
      if (power.isOdd) result *= factor;
      factor *= factor;
      power ~/= 2;
    }

    return result;
  }
}

int _findUnescapedSeparator(String text) {
  for (var i = 0; i < text.length; i++) {
    if (text[i] == r'\') {
      i++;
      continue;
    }

    if (text.startsWith('--', i)) {
      return i;
    }
  }

  return -1;
}

List<String> _splitUnescapedPipes(String text) {
  final groups = <String>[];
  var start = 0;
  var i = 0;

  while (i < text.length) {
    if (text[i] == r'\') {
      i += 2;
      continue;
    }

    if (text[i] == '|') {
      groups.add(text.substring(start, i));
      start = i + 1;
    }

    i++;
  }

  groups.add(text.substring(start));
  return groups;
}

String _unescapeRepeatText(String text) {
  final result = StringBuffer();
  var i = 0;

  while (i < text.length) {
    if (text[i] != r'\') {
      result.write(text[i]);
      i++;
      continue;
    }

    if (text.startsWith(r'\--', i)) {
      result.write('--');
      i += 3;
    } else if (text.startsWith(r'\|', i)) {
      result.write('|');
      i += 2;
    } else if (text.startsWith(r'\n', i)) {
      result.write('\n');
      i += 2;
    } else if (text.startsWith(r'\\', i)) {
      result.write(r'\');
      i += 2;
    } else {
      result.write(r'\');
      i++;
    }
  }

  return result.toString();
}

Future<void> repeatCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const usage =
      '## Usage\n'
      '`${commandPrefix}repeat <template> -- <values1> | <values2> ...`\n'
      '`${commandPrefix}repeat <text> -- <count>`\n'
      '## Parameters\n'
      '- `template`: Text containing `{}` placeholders.\n'
      '- `text`: Plain text to repeat.\n'
      '- `--`: Separates the template or text from its arguments.\n'
      '- `values`: Value groups used to replace placeholders.\n'
      '- `count`: Number of times to repeat the text (1–10).\n'
      '## Escape Sequences\n'
      '- `\\--`: Inserts a literal `--`.\n'
      '- `\\|`: Inserts a literal `|`.\n'
      '- `\\n`: Inserts a newline.\n'
      '- `\\\\`: Inserts a literal `\\`.\n'
      '- `\\{}`: Inserts a literal `{}`.\n';

  final input = args.join(' ');
  final separatorIndex = _findUnescapedSeparator(input);

  if (separatorIndex <= 0 || separatorIndex + 2 >= input.length) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final template = input.substring(0, separatorIndex).trim();

  final valuesText = input.substring(separatorIndex + 2).trim();

  final placeholderPattern = RegExp(r'(?<!\\)\{\}');
  final placeholderCount = placeholderPattern.allMatches(template).length;

  if (placeholderCount == 0) {
    final plainText = _unescapeRepeatText(template);
    final count = int.tryParse(_unescapeRepeatText(valuesText).trim());

    if (count == null || count < 1 || count > 10) {
      await editCommandMessage(message, client, usage);
      return;
    }

    await client.channels.editMessage(
      channelId: message.channelId,
      messageId: message.id,
      content: '$commandReplyPrefix${message.content}',
    );

    for (var i = 0; i < count; i++) {
      await client.channels.sendMessage(
        channelId: message.channelId,
        content: plainText,
      );

      if (i < count - 1) {
        await Future.delayed(const Duration(seconds: 2));
      }
    }

    return;
  }

  final valueGroups = _splitUnescapedPipes(valuesText)
      .map((group) => _splitQuotedArgs([group]))
      .toList();

  if (valueGroups.length != placeholderCount) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final count = valueGroups.first.length;

  if (count == 0 ||
      count > 10 ||
      valueGroups.any((group) => group.length != count)) {
    await editCommandMessage(message, client, usage);
    return;
  }

  await client.channels.editMessage(
    channelId: message.channelId,
    messageId: message.id,
    content: '$commandReplyPrefix${message.content}',
  );

  for (var i = 0; i < count; i++) {
    var placeholderIndex = 0;

    final generatedMessage = _unescapeRepeatText(
      template.replaceAllMapped(
        placeholderPattern,
        (_) => valueGroups[placeholderIndex++][i],
      ),
    );

    await client.channels.sendMessage(
      channelId: message.channelId,
      content: generatedMessage,
    );

    if (i < count - 1) {
      await Future.delayed(const Duration(seconds: 2));
    }
  }
}

List<String> _splitQuotedArgs(List<String> args) {
  final joined = args.join(' ');
  final result = <String>[];
  final current = StringBuffer();

  String? quoteChar;
  var escaping = false;

  for (var i = 0; i < joined.length; i++) {
    final ch = joined[i];

    if (escaping) {
      switch (ch) {
        case 'n':
          current.write('\n');
          break;
        case 't':
          current.write('\t');
          break;
        case 'r':
          current.write('\r');
          break;
        case '\\':
          current.write(r'\');
          break;
        case '"':
          current.write('"');
          break;
        case "'":
          current.write("'");
          break;
        default:
          // Preserve unknown escape sequences.
          current.write(r'\');
          current.write(ch);
      }

      escaping = false;
      continue;
    }

    if (ch == r'\') {
      escaping = true;
      continue;
    }

    if (quoteChar != null) {
      if (ch == quoteChar) {
        quoteChar = null;
      } else {
        current.write(ch);
      }
      continue;
    }

    if (ch == '"' || ch == "'") {
      quoteChar = ch;
      continue;
    }

    if (RegExp(r'\s').hasMatch(ch)) {
      if (current.isNotEmpty) {
        result.add(current.toString());
        current.clear();
      }
      continue;
    }

    current.write(ch);
  }

  if (escaping) {
    current.write(r'\');
  }

  if (current.isNotEmpty) {
    result.add(current.toString());
  }

  return result;
}

Future<void> embedCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const String usage =
      '## Usage\n'
      '`${commandPrefix}embed [options]`\n'
      '## Parameters\n'
      '- `--title <title>`: Set the embed title.\n'
      '- `-d, --description <description>`: Set the embed description.\n'
      '- `--color <hex>`: Set the embed color in hexadecimal format.\n'
      '- `--url <url>`: Set the URL attached to the embed title.\n'
      '- `--footer <text>`: Set the embed footer text.\n'
      '- `--image <url>`: Set the embed image.\n'
      '- `--thumbnail <url>`: Set the embed thumbnail.\n'
      '- `--timestamp`: Include the current timestamp.\n'
      '- `-h, --help`: Display this usage information.\n';

  final parser = ArgParser()
    ..addOption('title', help: 'Embed title.')
    ..addOption('description', abbr: 'd', help: 'Embed description.')
    ..addOption('color', help: 'Embed color in hexadecimal.')
    ..addOption('url', help: 'URL attached to the embed title.')
    ..addOption('footer', help: 'Embed footer text.')
    ..addOption('image', help: 'Embed image URL.')
    ..addOption('thumbnail', help: 'Embed thumbnail URL.')
    ..addFlag(
      'timestamp',
      defaultsTo: false,
      negatable: false,
      help: 'Include the current timestamp.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Display embed command usage.',
    );

  final normalizedArgs = _splitQuotedArgs(args);
  late ArgResults options;

  try {
    options = parser.parse(normalizedArgs);
  } on FormatException catch (e) {
    await client.channels.sendMessage(
      channelId: message.channelId,
      content: 'Invalid embed arguments: ${e.message}',
    );
    return;
  }

  if (options['help'] as bool) {
    await editCommandMessage(message, client, usage);
    return;
  }

  await client.channels.editMessage(
    channelId: message.channelId,
    messageId: message.id,
    content: '$commandReplyPrefix${message.content}',
  );

  final title = options['title'] as String?;
  final description = options['description'] as String?;
  final colorInput = options['color'] as String?;
  final url = options['url'] as String?;
  final footer = options['footer'] as String?;
  final image = options['image'] as String?;
  final thumbnail = options['thumbnail'] as String?;
  final timestamp = options['timestamp'] as bool;

  if ((title == null || title.isEmpty) &&
      (description == null || description.isEmpty)) {
    await editCommandMessage(
      message,
      client,
      'An embed requires a title or description.',
    );
    return;
  }

  if (title != null && title.length > 256) {
    await editCommandMessage(
      message,
      client,
      'Title cannot exceed 256 characters.',
    );
    return;
  }

  if (description != null && description.length > 4096) {
    await editCommandMessage(
      message,
      client,
      'Description cannot exceed 4096 characters.',
    );
    return;
  }

  int? color;

  if (colorInput != null) {
    final normalized = colorInput.replaceFirst('#', '');

    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(normalized)) {
      await editCommandMessage(
        message,
        client,
        'Invalid color. Use hexadecimal format, e.g. #5865F2.',
      );
      return;
    }

    color = int.parse(normalized, radix: 16);
  }

  final embed = RichEmbedRequest(
    title: (title != null && title.isNotEmpty)
        ? JsonNullable.of(title)
        : const JsonNullable.undefined(),
    description: (description != null && description.isNotEmpty)
        ? JsonNullable.of(description)
        : const JsonNullable.undefined(),
    color: color != null
        ? JsonNullable.of(color)
        : const JsonNullable.undefined(),
    url: (url != null && url.isNotEmpty)
        ? JsonNullable.of(url)
        : const JsonNullable.undefined(),
    footer: (footer != null && footer.isNotEmpty)
        ? JsonNullable.of(RichEmbedFooterRequest({'text': footer}))
        : const JsonNullable.undefined(),
    image: (image != null && image.isNotEmpty)
        ? JsonNullable.of(RichEmbedMediaRequest({'url': image}))
        : const JsonNullable.undefined(),
    thumbnail: (thumbnail != null && thumbnail.isNotEmpty)
        ? JsonNullable.of(RichEmbedMediaRequest({'url': thumbnail}))
        : const JsonNullable.undefined(),
    timestamp: timestamp
        ? JsonNullable.of(DateTime.now().toUtc().toIso8601String())
        : const JsonNullable.undefined(),
  );

  // Why the fuck did SDK not work but Dio works
  await dio.post(
    'https://api.fluxer.app/v1/channels/${message.channelId}/messages',
    data: {
      'embeds': [embed.toJson()],
    },
    options: Options(contentType: Headers.jsonContentType),
  );
}

Future<void> purgeCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  const usage =
      '## Usage\n'
      '`${commandPrefix}purge <count>`\n'
      '## Parameters\n'
      '- `count`: Number of your messages to delete (1–100).';

  if (args.length != 1) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final count = int.tryParse(args.first);

  if (count == null || count < 1 || count > 100) {
    await editCommandMessage(message, client, usage);
    return;
  }

  final userId = message.author.id.toString();
  final List<String> messageIds = [];

  String? before = message.id;

  while (messageIds.length < count) {
    final messages = await client.channels.listMessages(
      channelId: message.channelId,
      limit: '100',
      before: before,
    );

    if (messages.isEmpty) break;

    for (final msg in messages) {
      if (msg.author.id.toString() == userId) {
        messageIds.add(msg.id.toString());

        if (messageIds.length >= count) break;
      }
    }

    before = messages.last.id.toString();
  }

  if (messageIds.isEmpty) {
    await editCommandMessage(message, client, 'No messages found to delete.');
    return;
  }

  await editCommandMessage(
    message,
    client,
    'Deleting ${messageIds.length} messages.',
  );

  for (final id in messageIds) {
    await client.channels.deleteMessage(
      channelId: message.channelId,
      messageId: id,
    );
  }

  await editCommandMessage(
    message,
    client,
    'Successfully deleted ${messageIds.length} messages.',
  );

  await editCommandMessage(
    message,
    client,
    'Successfully deleted ${messageIds.length} messages.',
  );
}

final List<Command> commands = [
  Command(
    name: 'ping',
    description: 'Check whether the bot is responsive.',
    handler: pingCommand,
    aliases: ['p'],
  ),
  Command(
    name: 'hello',
    description: 'Send a greeting.',
    handler: helloCommand,
    aliases: ['hi'],
  ),
  Command(
    name: 'help',
    description: 'List available commands and their usage.',
    handler: helpCommand,
    aliases: ['h', '?'],
  ),
  Command(
    name: 'version',
    description: 'Display the current selfbot version.',
    handler: versionCommand,
    aliases: ['v'],
  ),
  Command(
    name: 'uptime',
    description: 'Display how long the selfbot has been running.',
    handler: uptimeCommand,
    aliases: ['up'],
  ),
  Command(
    name: 'timestamp',
    description: 'Get the current Unix timestamp in milliseconds (UTC).',
    handler: timestampCommand,
    aliases: ['time'],
  ),
  Command(
    name: 'coinflip',
    description: 'Flip a coin one or more times and count the results.',
    handler: coinflipCommand,
    aliases: ['flip', 'cf'],
  ),
  Command(
    name: 'dice',
    description: 'Roll one or more dice with customizable counts and sides.',
    handler: diceCommand,
    aliases: ['roll', 'd'],
  ),
  Command(
    name: 'convert',
    description: 'Convert values between supported length, weight, and temperature units.',
    handler: convertCommand,
    aliases: ['conv'],
  ),
  Command(
    name: 'calc',
    description:
        'Evaluate mathematical expressions with arithmetic operations.',
    handler: calcCommand,
    aliases: ['calculate', 'math'],
  ),
  Command(
    name: 'repeat',
    description: 'Repeat plain text a specified number of times or generate messages using templates and value groups.',
    handler: repeatCommand,
    aliases: ['say', 'echo'],
  ),
  Command(
    name: 'embed',
    description:
        'Send a rich embed message with customizable content and styling.',
    handler: embedCommand,
    aliases: ['em'],
  ),
  Command(
    name: 'purge',
    description: 'Delete a specified number of your own messages in the current channel.',
    handler: purgeCommand,
    aliases: ['clear', 'prune'],
  ),
];
