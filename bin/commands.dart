import 'dart:math';

import 'package:dio/dio.dart';
import 'package:fluxer_dart/fluxer_client.dart';
import 'package:fluxer_dart/models/message_response_schema.dart';
import 'package:fluxer_selfbot/src/version.dart';
import 'package:human_readable_formats/human_readable_formats.dart';

import 'handle_commands.dart';

Future<void> pingCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final stopwatch = Stopwatch()..start();

  try {
    await client.users.getCurrentUser();
    stopwatch.stop();
  } on DioException {
    stopwatch.stop();
    rethrow;
  }

  await editCommandMessage(
    message,
    client,
    'Pong! ${stopwatch.elapsedMilliseconds}ms',
  );
}

Future<void> helloCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final String name = args.isEmpty ? 'World' : args.join(' ');

  await editCommandMessage(message, client, 'Hello, $name!');
}

Future<void> helpCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final buffer = StringBuffer();

  buffer.writeln('Available commands:');
  for (final command in commands) {
    buffer.writeln('- ${command.name} - ${command.description}');

    if (command.aliases.isNotEmpty) {
      buffer.writeln('  Aliases: ${command.aliases.join(', ')}');
    }
  }

  await editCommandMessage(message, client, buffer.toString());
}

Future<void> versionCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  await editCommandMessage(message, client, packageVersion);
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
    '${DateTime.timestamp().millisecondsSinceEpoch}',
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
      'Usage: ${commandPrefix}coinflip [count]\n'
      'Count must be between 1 and 100.',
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
  if (args.isEmpty) {
    await editCommandMessage(
      message,
      client,
      'Usage: ${commandPrefix}dice <notation>\n'
      'Examples: ${commandPrefix}dice 1d20 | ${commandPrefix}dice 2d6 | ${commandPrefix}dice 1d20 1d100',
    );
    return;
  }

  final results = <String>[];
  final totals = <int>[];

  for (final argument in args) {
    final match = RegExp(
      r'^(\d*)d(\d+)$',
      caseSensitive: false,
    ).firstMatch(argument);

    if (match == null) {
      await editCommandMessage(
        message,
        client,
        'Invalid dice notation: $argument\n'
        'Use formats like 1d20, 2d6, or d100.',
      );
      return;
    }

    final count = match.group(1)!.isEmpty
        ? 1
        : int.tryParse(match.group(1)!) ?? 0;

    final sides = int.tryParse(match.group(2)!) ?? 0;

    if (count < 1 || count > 100) {
      await editCommandMessage(
        message,
        client,
        'Dice count must be between 1 and 100.',
      );
      return;
    }

    if (sides < 2 || sides > 1000000) {
      await editCommandMessage(
        message,
        client,
        'Dice sides must be between 2 and 1000000.',
      );
      return;
    }

    final rolls = List.generate(count, (_) => _random.nextInt(sides) + 1);

    final total = rolls.reduce((a, b) => a + b);

    results.add('**${count}d$sides:** ${rolls.join(', ')} = **$total**');

    totals.add(total);
  }

  final output = StringBuffer();

  output.writeAll(results, '\n');

  await editCommandMessage(message, client, output.toString());
}

Future<void> convertCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  if (args.length != 3) {
    await editCommandMessage(
      message,
      client,
      'Usage: ${commandPrefix}convert <value> <from> <to>\n'
      'Example: ${commandPrefix}convert 10 km mi\n'
      'Supported: km, mi, m, ft, cm, in, kg, lb, g, mg, c, f.',
    );
    return;
  }

  final value = double.tryParse(args[0]);
  final from = args[1].toLowerCase();
  final to = args[2].toLowerCase();

  if (value == null || !value.isFinite) {
    await editCommandMessage(message, client, 'Invalid number: ${args[0]}');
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
    await editCommandMessage(
      message,
      client,
      'Unsupported unit. Use: km, mi, m, ft, cm, in, kg, lb, g, mg, c, f.',
    );
    return;
  }

  if (dimensions[from] != dimensions[to]) {
    await editCommandMessage(
      message,
      client,
      'Cannot convert $from to $to because they are different unit types.',
    );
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
  if (args.isEmpty) {
    await editCommandMessage(
      message,
      client,
      'Usage: ${commandPrefix}calc <expression>\nExample: ${commandPrefix}calc 10 * (5 + 2)',
    );
    return;
  }

  final expression = args.join(' ');

  try {
    final result = _Calculator(expression).evaluate();

    await editCommandMessage(message, client, '🧮 $expression = $result');
  } catch (e) {
    await editCommandMessage(message, client, 'Calculator error: $e');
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

Future<void> repeatCommand(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
) async {
  final separatorIndex = args.indexOf('--');

  if (separatorIndex <= 0 || separatorIndex == args.length - 1) {
    await editCommandMessage(
      message,
      client,
      'Usage: ${commandPrefix}repeat <template> -- <values1> | <values2> ...',
    );
    return;
  }

  final template = args.take(separatorIndex).join(' ');
  final valuesText = args.skip(separatorIndex + 1).join(' ');

  final placeholderCount = RegExp(r'\{\}').allMatches(template).length;

  if (placeholderCount == 0) {
    await editCommandMessage(
      message,
      client,
      'Template must contain at least one {} placeholder.',
    );
    return;
  }

  final valueGroups = valuesText
      .split('|')
      .map((group) => group.trim().split(RegExp(r'\s+')))
      .toList();

  if (valueGroups.length != placeholderCount) {
    await editCommandMessage(
      message,
      client,
      'Expected $placeholderCount value groups, '
      'but received ${valueGroups.length}.',
    );
    return;
  }

  final count = valueGroups.first.length;

  if (count == 0 ||
      count > 10 ||
      valueGroups.any((group) => group.length != count)) {
    await editCommandMessage(
      message,
      client,
      'Each value group must contain the same number of values '
      '(1–10).',
    );
    return;
  }

  await client.channels.editMessage(
    channelId: message.channelId,
    messageId: message.id,
    content: '-# ↳ ${message.content}',
  );

  for (var i = 0; i < count; i++) {
    var placeholderIndex = 0;

    final generatedMessage = template.replaceAllMapped(
      RegExp(r'\{\}'),
      (_) => valueGroups[placeholderIndex++][i],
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

final List<Command> commands = [
  Command(
    name: 'ping',
    description: 'Check if the bot is online.',
    handler: pingCommand,
    aliases: ['p'],
  ),
  Command(
    name: 'hello',
    description: 'Say hello.',
    handler: helloCommand,
    aliases: ['hi'],
  ),
  Command(
    name: 'help',
    description: 'Display available commands.',
    handler: helpCommand,
    aliases: ['h', '?'],
  ),
  Command(
    name: 'version',
    description: 'Get the current selfbot version.',
    handler: versionCommand,
    aliases: ['v'],
  ),
  Command(
    name: 'uptime',
    description: 'Get the selfbot uptime.',
    handler: uptimeCommand,
    aliases: ['up'],
  ),
  Command(
    name: 'timestamp',
    description: 'Get the Unix UTC timestamp in millisecond precision.',
    handler: timestampCommand,
    aliases: ['time'],
  ),
  Command(
    name: 'coinflip',
    description: 'Flip a coin.',
    handler: coinflipCommand,
    aliases: ['flip', 'cf'],
  ),
  Command(
    name: 'dice',
    description: 'Roll a dice with a specified number of sides.',
    handler: diceCommand,
    aliases: ['roll', 'd'],
  ),
  Command(
    name: 'convert',
    description: 'Convert between supported units.',
    handler: convertCommand,
    aliases: ['conv'],
  ),
  Command(
    name: 'calc',
    description: 'Calculate a mathematical expression.',
    handler: calcCommand,
    aliases: ['calculate', 'math'],
  ),
  Command(
    name: 'repeat',
    description:
        'Repeat a message using a template and a supplied list of values.',
    handler: repeatCommand,
    aliases: ['say', 'echo'],
  ),
];
