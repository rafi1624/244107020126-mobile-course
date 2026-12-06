import '../../domain/entities/auth_session.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/remote/auth_remote_datasource.dart';

/// Implementasi AuthRepository (Data Layer)
/// Menghubungkan Domain ke Data Source Remote (Dio) dengan dukungan
/// in-memory profile cache (Cache-First, TTL 60 detik) untuk mengurangi
/// request jaringan berulang.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    Duration profileCacheTtl = const Duration(seconds: 60),
  })  : _remoteDataSource = remoteDataSource,
        _profileCacheTtl = profileCacheTtl;

  final AuthRemoteDataSource _remoteDataSource;
  final Duration _profileCacheTtl;

  UserProfile? _cachedProfile;
  String? _cachedProfileToken;
  DateTime? _cachedProfileAt;

  @override
  String get baseUrl => _remoteDataSource.baseUrl;

  @override
  set baseUrl(String url) {
    _remoteDataSource.baseUrl = url;
    _invalidateProfileCache();
  }

  void _invalidateProfileCache() {
    _cachedProfile = null;
    _cachedProfileToken = null;
    _cachedProfileAt = null;
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) {
    _invalidateProfileCache();
    return _remoteDataSource.login(email: email, password: password);
  }

  @override
  Future<String> refresh(String refreshToken) {
    return _remoteDataSource.refresh(refreshToken);
  }

  @override
  Future<void> logout() {
    _invalidateProfileCache();
    return _remoteDataSource.logout();
  }

  @override
  Future<UserProfile> fetchProfile(String accessToken) async {
    final now = DateTime.now();
    if (_cachedProfile != null &&
        _cachedProfileToken == accessToken &&
        _cachedProfileAt != null &&
        now.difference(_cachedProfileAt!) < _profileCacheTtl) {
      return _cachedProfile!;
    }

    final profile = await _remoteDataSource.fetchProfile(accessToken);
    _cachedProfile = profile;
    _cachedProfileToken = accessToken;
    _cachedProfileAt = now;
    return profile;
  }
}

