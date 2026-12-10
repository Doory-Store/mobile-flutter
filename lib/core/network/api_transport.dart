import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_exception.dart';
import 'auth_token.dart';

/// Read-only catalog access. Everything outside the auth endpoints stays
/// GET-only.
abstract class ApiTransport {
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
  });
}

/// Writes, allowed ONLY for the exact buyer auth / account calls the app
/// makes ([isAuthWritePath]).
abstract class AuthWriteTransport {
  /// [headers] carries only request metadata (`Idempotency-Key`).
  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, String>? headers,
  });
  Future<dynamic> patch(
    String path, {
    Object? data,
    Map<String, String>? headers,
  });
  Future<dynamic> delete(String path, {Map<String, String>? headers});
}

/// Every write the app may send, by method. Nothing else leaves the app:
/// the rest of the API stays GET-only.
// BACKEND: AVAILABLE (all of these are in routes/api.php)
const authWriteAllowlist = <String, Set<String>>{
  'POST': {
    '/auth/otp',
    '/auth/otp/verify',
    '/auth/login',
    '/auth/social/google',
    '/auth/logout',
    '/me/phone-change/request-old',
    '/me/phone-change/request-new',
    '/me/phone-change/complete',
    '/me/data-requests',
    // Account data (MD-13).
    '/favorites',
    '/product-watches',
    '/carts',
    // Cart + checkout (MD-22).
    '/addresses',
    '/checkouts',
  },
  'PATCH': {'/me', '/me/credentials'},
  'DELETE': {},
};

const _uuid =
    '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    '[0-9a-fA-F]{12}';

/// A URL-encoded path segment (store slug, coupon code): no `/`.
const _segment = '[A-Za-z0-9._~%-]+';

/// Writes with an id in the path, by method. Each pattern is one exact
/// route the app calls.
final authWritePatterns = <String, List<RegExp>>{
  'POST': [
    RegExp('^/stores/$_segment/follow\$'),
    RegExp(r'^/notifications/\d+/read$'),
    RegExp('^/carts/$_uuid/lines\$'),
    RegExp('^/carts/$_uuid/attach\$'),
    RegExp('^/carts/$_uuid/coupons\$'),
    RegExp('^/checkouts/$_uuid/payment\$'),
    // The buyer's product question (MD-36).
    RegExp(r'^/products/\d+/questions$'),
    // The buyer's product review (MD-35).
    RegExp('^/orders/$_uuid/product-reviews\$'),
  ],
  'PATCH': [RegExp('^/carts/$_uuid/lines/\\d+\$'), RegExp(r'^/addresses/\d+$')],
  'DELETE': [
    RegExp(r'^/me/sessions/\d+$'),
    RegExp(r'^/favorites/\d+$'),
    RegExp(r'^/product-watches/\d+$'),
    RegExp('^/stores/$_segment/follow\$'),
    RegExp('^/carts/$_uuid/lines/\\d+\$'),
    RegExp('^/carts/$_uuid/coupons/$_segment\$'),
    RegExp(r'^/addresses/\d+$'),
  ],
};

/// True only for an allow-listed `METHOD path` ([authWriteAllowlist] or one
/// of [authWritePatterns]). Query strings are refused.
bool isAuthWritePath(String method, String path) {
  final verb = method.toUpperCase();
  if (path.contains('?') || path.contains('#')) return false;
  if (path.contains('..') || path.contains('://') || path.contains('//')) {
    return false;
  }
  if (authWriteAllowlist[verb]?.contains(path) ?? false) return true;
  for (final pattern in authWritePatterns[verb] ?? const <RegExp>[]) {
    if (pattern.hasMatch(path)) return true;
  }
  return false;
}

class DioApiTransport implements ApiTransport, AuthWriteTransport {
  DioApiTransport(this.config, {Dio? dio, AuthTokenHolder? tokens})
    : dio = dio ?? buildDio(config, tokens: tokens);

  final AppConfig config;
  final Dio dio;

  void close() => dio.close(force: true);

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
  }) async {
    if (!config.hasBaseUrl) {
      throw const ApiException(ApiFailureKind.network, 'missing base url');
    }
    try {
      final response = await dio.get<dynamic>(
        path,
        queryParameters: query,
        cancelToken: cancelToken,
      );
      return response.data;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        throw const ApiCancelled();
      }
      final mapped = error.error;
      if (mapped is ApiException) throw mapped;
      throw mapDioException(error);
    }
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) => _write('POST', path, data, headers);

  @override
  Future<dynamic> patch(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) => _write('PATCH', path, data, headers);

  @override
  Future<dynamic> delete(String path, {Map<String, String>? headers}) =>
      _write('DELETE', path, null, headers);

  Future<dynamic> _write(
    String method,
    String path,
    Object? data,
    Map<String, String>? headers,
  ) async {
    if (!isAuthWritePath(method, path)) {
      throw ArgumentError.value(path, 'path', '$method is auth-only');
    }
    if (!config.hasBaseUrl) {
      throw const ApiException(ApiFailureKind.network, 'missing base url');
    }
    try {
      final response = await dio.request<dynamic>(
        path,
        data: data,
        options: Options(
          method: method,
          contentType: Headers.jsonContentType,
          headers: headers,
        ),
      );
      return response.data;
    } on DioException catch (error) {
      final mapped = error.error;
      if (mapped is ApiException) throw mapped;
      throw mapDioException(error);
    }
  }
}

/// No interceptor logs requests: there is deliberately no [LogInterceptor],
/// so headers (Bearer token) and bodies (phone, OTP, password) never reach
/// the console.
Dio buildDio(AppConfig config, {AuthTokenHolder? tokens}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: config.baseUrl,
      connectTimeout: config.timeout,
      receiveTimeout: config.timeout,
      sendTimeout: config.timeout,
      responseType: ResponseType.json,
      headers: const {'Accept': 'application/json', 'Accept-Language': 'ar'},
    ),
  );
  dio.interceptors.add(DooryHeaderInterceptor(config));
  if (tokens != null) dio.interceptors.add(AuthInterceptor(tokens));
  dio.interceptors.add(DooryErrorInterceptor());
  return dio;
}

class DooryHeaderInterceptor extends Interceptor {
  DooryHeaderInterceptor(this.config);

  final AppConfig config;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Accept'] = 'application/json';
    options.headers['Accept-Language'] = 'ar';
    options.connectTimeout = config.timeout;
    options.receiveTimeout = config.timeout;
    options.sendTimeout = config.timeout;
    if (config.baseUrl.isNotEmpty) {
      options.baseUrl = config.baseUrl;
    }
    handler.next(options);
  }
}

class DooryErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.type == DioExceptionType.cancel || err.error is ApiException) {
      handler.next(err);
      return;
    }
    final mapped = mapDioException(err);
    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: mapped,
        message: mapped.message,
      ),
    );
  }
}
