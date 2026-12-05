import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:altcha_lib/altcha_lib.dart';
import 'package:altcha_lib/algorithms.dart' show adaptiveDeriveKey;

Future<Map<String, dynamic>> solveAltchaV2(
  Map<String, dynamic> challengeJson,
) async {
  final challenge = Challenge.fromJson(challengeJson);
  final solution = await solveChallengeIsolates(
    challenge: challenge,
    deriveKey: adaptiveDeriveKey,
    concurrency: 4,
  );
  if (solution == null) {
    throw Exception('Failed to solve ALTCHA v2 challenge.');
  }
  return solution.toJson();
}

Dio createFluxerDio(BaseOptions baseOptions) {
  final dio = Dio(baseOptions);

  dio.interceptors.add(
    InterceptorsWrapper(
      onError: (DioException error, ErrorInterceptorHandler handler) async {
        final response = error.response;
        final data = response?.data;

        if (response?.statusCode == 400 &&
            data is Map<String, dynamic> &&
            (data['code'] == 'CAPTCHA_REQUIRED' ||
                data['code'] == 'INVALID_CAPTCHA')) {
          final challenge = data['altcha_challenge'] as Map<String, dynamic>?;

          if (challenge != null) {
            final solution = await solveAltchaV2(challenge);
            final tokenPayload = jsonEncode({
              'challenge': {
                'parameters': challenge['parameters'],
                'signature': challenge['signature'],
              },
              'solution': solution,
            });
            final captchaToken = base64Encode(utf8.encode(tokenPayload));
            final retryOptions = error.requestOptions;
            retryOptions.headers['X-Captcha-Token'] = captchaToken;

            try {
              final retryResponse = await dio.fetch(retryOptions);
              return handler.resolve(retryResponse);
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          }
        }

        return handler.next(error);
      },
    ),
  );

  return dio;
}
