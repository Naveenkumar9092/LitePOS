import "package:dio/dio.dart";
import "../constants/api_endpoints.dart";
import "../constants/app_constants.dart";
import "../storage/storage_service.dart";

class AuthInterceptor extends Interceptor {
  final IStorageService _storageService;
  static Future<String?>? _refreshFuture;

  AuthInterceptor(this._storageService);

  Future<String?> _tryRefreshAccessToken() async {
    if (_refreshFuture != null) {
      return _refreshFuture;
    }

    _refreshFuture = _performTokenRefresh();
    try {
      return await _refreshFuture;
    } finally {
      _refreshFuture = null;
    }
  }

  Future<String?> _performTokenRefresh() async {
    final accessToken = await _storageService.read(AppConstants.tokenKey);
    final refreshToken = await _storageService.read(AppConstants.refreshTokenKey);
    if (accessToken == null ||
        accessToken.isEmpty ||
        accessToken.startsWith("offline-token") ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      return null;
    }

    try {
      final dio = Dio(BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
      ));
      final res = await dio.post(
        ApiEndpoints.refreshToken,
        data: {
          "accessToken": accessToken,
          "refreshToken": refreshToken,
        },
      );
      final data = res.data?["data"];
      if (data is Map<String, dynamic>) {
        final newAccess = data["accessToken"]?.toString();
        final newRefresh = data["refreshToken"]?.toString();
        if (newAccess != null && newAccess.isNotEmpty) {
          await _storageService.write(AppConstants.tokenKey, newAccess);
          if (newRefresh != null && newRefresh.isNotEmpty) {
            await _storageService.write(AppConstants.refreshTokenKey, newRefresh);
          }
          return newAccess;
        }
      }
    } catch (_) {
      // Refresh failed; caller will clear stale tokens
    }
    return null;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _storageService.read(AppConstants.tokenKey);

    if (token != null && token.isNotEmpty && !token.startsWith("offline-token")) {
      options.headers["Authorization"] = "Bearer $token";
    }

    final deviceId = await _storageService.read(AppConstants.deviceIdKey);
    if (deviceId != null && deviceId.isNotEmpty) {
      options.headers["X-Device-Id"] = deviceId;
    }

    options.headers["Accept"] = "application/json";
    options.headers["Content-Type"] = "application/json";

    return handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401) {
      final path = err.requestOptions.path;
      if (!path.contains("/auth/logout") &&
          !path.contains("/auth/login") &&
          !path.contains("/auth/refresh")) {
        final refreshedToken = await _tryRefreshAccessToken();
        if (refreshedToken != null && refreshedToken.isNotEmpty) {
          try {
            final retryDio = Dio(BaseOptions(
              baseUrl: ApiEndpoints.baseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
            ));
            final opts = err.requestOptions;
            opts.headers["Authorization"] = "Bearer $refreshedToken";
            final response = await retryDio.fetch<dynamic>(opts);
            return handler.resolve(response);
          } catch (_) {
            // Fall through to clear invalid tokens
          }
        }
        await _storageService.delete(AppConstants.tokenKey);
        await _storageService.delete(AppConstants.refreshTokenKey);
      }
    }
    return handler.next(err);
  }
}

