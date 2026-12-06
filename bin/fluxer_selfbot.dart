import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:dio/dio.dart';
import 'package:fluxer_dart/fluxer_client.dart';
import 'package:fluxer_dart/gateway_client/gateway_connection.dart';
import 'package:fluxer_dart/gateway_client/gateway_event.dart';
import 'package:fluxer_dart/models/user_private_response.dart';
import 'package:cryptography/cryptography.dart';

import 'package:fluxer_selfbot/src/version.dart';

import 'fluxer_dio.dart';
import 'handle_commands.dart';

final Stopwatch appUptimeStopwatch = Stopwatch()..start();

late final GatewayConnection gateway;

late final Dio dio;

ArgParser createArgParser() {
  return ArgParser()
    ..addFlag(
      'logout',
      negatable: false,
      help: 'Log out and delete the saved session.',
    )
    ..addFlag(
      'version',
      abbr: 'v',
      negatable: false,
      help: 'Display application version.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Display usage information.',
    );
}

class SessionStore {
  final _cipher = AesGcm.with256bits();
  String? _memoryToken;
  bool _secureAvailable = true;

  File get _sessionFile {
    final dir =
        Platform.environment['XDG_CONFIG_HOME'] ??
        (Platform.isWindows
            ? Platform.environment['APPDATA']
            : '${Platform.environment['HOME']}/.config') ??
        '.';
    return File('$dir/fluxer_selfbot/session.enc');
  }

  Future<SecretKey> _deriveKey() async {
    final seed =
        '${Platform.environment['USER'] ?? Platform.environment['USERNAME']}:'
        '${Platform.environment['HOME'] ?? Platform.environment['USERPROFILE']}:'
        'fluxer_selfbot_v1';
    final hash = await Sha256().hash(utf8.encode(seed));
    return SecretKey(hash.bytes);
  }

  Future<String?> read() async {
    if (!_secureAvailable) return _memoryToken;
    try {
      final file = _sessionFile;
      if (!await file.exists()) return null;

      final raw = base64Decode(await file.readAsString());
      final secretBox = SecretBox.fromConcatenation(
        raw,
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      );
      final clearBytes = await _cipher.decrypt(
        secretBox,
        secretKey: await _deriveKey(),
      );
      _memoryToken = utf8.decode(clearBytes);
      return _memoryToken;
    } catch (e) {
      _disable(e);
      return _memoryToken;
    }
  }

  Future<void> write(String token) async {
    _memoryToken = token;
    if (!_secureAvailable) return;
    try {
      final file = _sessionFile;
      await file.parent.create(recursive: true);

      final secretBox = await _cipher.encrypt(
        utf8.encode(token),
        secretKey: await _deriveKey(),
      );
      await file.writeAsString(base64Encode(secretBox.concatenation()));
      if (!Platform.isWindows) {
        await Process.run('chmod', ['600', file.path]);
      }
    } catch (e) {
      _disable(e);
    }
  }

  Future<void> delete() async {
    _memoryToken = null;
    if (!_secureAvailable) return;
    try {
      final file = _sessionFile;
      if (await file.exists()) await file.delete();
    } catch (e) {
      _disable(e);
    }
  }

  void _disable(Object error) {
    _secureAvailable = false;
    print('Warning: Secure storage unavailable.');
    print('Session will only be kept in memory.');
    print('Storage error: $error');
  }

  bool get isSecureStorageAvailable => _secureAvailable;
}

final SessionStore storage = SessionStore();

String? readPassword(String prompt) {
  stdout.write(prompt);

  if (!stdin.hasTerminal) {
    return stdin.readLineSync();
  }

  final previousEchoMode = stdin.echoMode;

  try {
    stdin.echoMode = false;
    return stdin.readLineSync();
  } finally {
    stdin.echoMode = previousEchoMode;
    stdout.writeln();
  }
}

Future<String?> totpAuth(Dio dio, String ticket) async {
  while (true) {
    final code = readPassword('Authentication Code: ');

    if (code == null) {
      print('Input closed.');
      return null;
    }

    if (code.isEmpty) {
      print('Authentication code cannot be empty.');
      continue;
    }

    try {
      final response = await dio.post(
        '/auth/login/mfa/totp',
        data: {'code': code, 'ticket': ticket},
      );

      return response.data['token'] as String?;
    } on DioException catch (e) {
      final body = e.response?.data;

      final errorCode = body is Map ? body['code'] : body;

      if (errorCode == 'INVALID_CODE') {
        print('Invalid code! Please try again.');
        continue;
      }

      print('MFA authentication failed.');
      print('HTTP Status: ${e.response?.statusCode}');
      print('Fluxer error: $body');

      return null;
    }
  }
}

Future<String?> getToken(Dio dio) async {
  stdout.write('Fluxer Email: ');

  final email = stdin.readLineSync();

  if (email == null || email.trim().isEmpty) {
    print('Email cannot be empty.');
    return null;
  }

  final password = readPassword('Fluxer Password: ');

  if (password == null || password.isEmpty) {
    print('Password cannot be empty.');
    return null;
  }

  try {
    final response = await dio.post(
      '/auth/login',
      data: {'email': email.trim(), 'password': password},
    );

    final data = Map<String, dynamic>.from(response.data);

    if (data['mfa'] == true) {
      print('Encountered Multi-factor Authentication');

      final ticket = data['ticket'] as String?;

      if (ticket == null || ticket.isEmpty) {
        print('MFA ticket missing.');
        return null;
      }

      final methods = List<String>.from(data['allowed_methods'] ?? []);

      if (methods.contains('totp') || methods.contains('backup_codes')) {
        return await totpAuth(dio, ticket);
      }

      print('Unsupported MFA methods: $methods');
      return null;
    }

    return data['token'] as String?;
  } on DioException catch (e) {
    print('Login failed.');
    print('HTTP Status: ${e.response?.statusCode}');
    print('Fluxer error: ${e.response?.data}');

    return null;
  }
}

Future<void> logout(Dio dio, String? token) async {
  if (token == null) {
    print('No saved session!');
    return;
  }

  dio.options.headers['Authorization'] = token;

  try {
    final client = FluxerClient(dio);

    await client.auth.logoutUser();

    await storage.delete();

    dio.options.headers.remove('Authorization');

    print('Successfully logged out!');
  } on DioException catch (e) {
    print('Logout failed.');
    print('HTTP Status: ${e.response?.statusCode}');
    print('Fluxer error: ${e.response?.data}');
  }
}

Future<UserPrivateResponse?> validateToken(FluxerClient client) async {
  try {
    return await client.users.getCurrentUser();
  } on DioException catch (e) {
    if (e.response?.statusCode == 401) {
      print('Invalid or expired token!');
      await storage.delete();
      return null;
    }
    rethrow;
  }
}

Future<void> main(List<String> arguments) async {
  appUptimeStopwatch;
  final parser = createArgParser();

  late ArgResults results;

  try {
    results = parser.parse(arguments);
  } on FormatException catch (e) {
    print('Error: ${e.message}');
    print(parser.usage);

    exitCode = 64;
    return;
  }

  if (results['help'] as bool) {
    print(parser.usage);
    return;
  }

  if (results['version'] as bool) {
    print('Fluxer Selfbot v$packageVersion');
    return;
  }

  print(
    'Stupid personal selfbot for Fluxer v$packageVersion\n'
    'Copyright 2026 Podchara Phanthakhot Apache 2.0\n',
  );

  dio = createFluxerDio(BaseOptions(baseUrl: 'https://api.fluxer.app/v1'));

  final String? savedUserToken = await storage.read();

  if (results['logout'] as bool) {
    await logout(dio, savedUserToken);
    return;
  }

  String? userToken = savedUserToken;

  if (userToken == null || userToken.isEmpty) {
    print('Saved session not found! Login required.');

    userToken = await getToken(dio);

    if (userToken == null || userToken.isEmpty) {
      print('Authentication failed.');
      return;
    }

    await storage.write(userToken);
  } else {
    print('Found a saved session token!');
  }

  print('Checking authentication...');

  dio.options.headers['Authorization'] = userToken;
  final client = FluxerClient(dio);

  final UserPrivateResponse? userTemp;
  try {
    userTemp = await validateToken(client);

    if (userTemp == null) {
      print('Session invalid. Please log in again.');
      return;
    }
  } on DioException catch (e) {
    print('Could not verify session.');
    print('HTTP Status: ${e.response?.statusCode}');
    print('Error: ${e.response?.data}');

    return;
  }

  final UserPrivateResponse user = userTemp;

  print(
    'Logged in as '
    '${user.username}#${user.discriminator} '
    '(${user.id})!',
  );

  gateway = GatewayConnection(dio: dio, token: userToken);

  gateway.events.listen((event) async {
    if (event is MessageCreateEvent) {
      final message = event.message;

      if (message.author.id == user.id &&
          message.content.startsWith(commandPrefix)) {
        await handleCommands(message, client);
      }
    }
  });

  await gateway.connect();

  print('Gateway connected! Listening for messages...');
}
