import 'package:fluxer_dart/export.dart';

import 'commands.dart';

const String commandPrefix = ',,';

final Stopwatch appUptimeStopwatch = Stopwatch()..start();

typedef CommandHandler = Future<void> Function(
  MessageResponseSchema message,
  FluxerClient client,
  List<String> args,
);

class Command {
  final String name;
  final String description;
  final CommandHandler handler;
  final List<String> aliases;

  const Command({
    required this.name,
    required this.description,
    required this.handler,
    this.aliases = const [],
  });
}

Future<void> editCommandMessage(
  MessageResponseSchema message,
  FluxerClient client,
  String response,
) async {
  await client.channels.editMessage(
    channelId: message.channelId,
    messageId: message.id,
    content: '-# ↳ ${message.content}\n$response',
  );
}

Future<void> handleCommands(
  MessageResponseSchema message,
  FluxerClient client,
) async {
  if (!message.content.startsWith(commandPrefix)) return;

  final String content = message.content.substring(commandPrefix.length).trim();

  if (content.isEmpty) return;

  final List<String> parts = content.split(RegExp(r'\s+'));

  final String commandName = parts.first.toLowerCase();
  final List<String> args = parts.skip(1).toList();

  Command? command;

  for (final registeredCommand in commands) {
    if (registeredCommand.name == commandName ||
        registeredCommand.aliases.contains(commandName)) {
      command = registeredCommand;
      break;
    }
  }

  if (command == null) {
    await editCommandMessage(message, client, 'Unknown command: $commandName');
    return;
  }

  try {
    await command.handler(message, client, args);
  } catch (e, stackTrace) {
    await editCommandMessage(
      message,
      client,
      'Error executing command $commandName: $e',
    );

    print(stackTrace);
  }
}
