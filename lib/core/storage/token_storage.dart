import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum ActiveSessionSlot { primary, memberDeputy }

abstract interface class TokenStorage {
  Future<String?> readToken();

  Future<void> writeToken(String token, {bool persist = true});

  Future<void> clearToken();
}

/// Optional capabilities implemented by the app's real storage. Keeping
/// these outside [TokenStorage] preserves the small test/repository contract
/// used by the existing data-layer tests.
abstract interface class SessionTokenSlots {
  Future<String?> readPrimaryToken();

  Future<String?> readMemberDeputyToken();

  Future<String?> readActiveToken();

  Future<ActiveSessionSlot> readActiveSessionSlot();

  Future<void> writeMemberDeputyToken(String token, {required bool persist});

  Future<void> activateMemberDeputy({required bool persist});

  Future<void> clearMemberDeputyToken();

  Future<bool> handleUnauthorized({
    String? requestToken,
    bool primaryTokenOnly = false,
  });

  void setMemberDeputyExpiryHandler(Future<void> Function()? handler);

  void setPrimarySessionExpiryHandler(Future<void> Function()? handler);
}

class SessionTokenStorage implements TokenStorage, SessionTokenSlots {
  SessionTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _accessTokenKey = 'access_token';
  static const _memberDeputyTokenKey = 'member_deputy_access_token';
  static const _activeSessionKey = 'active_session_slot';

  final FlutterSecureStorage _storage;
  String? _memoryPrimaryToken;
  String? _memoryMemberDeputyToken;
  ActiveSessionSlot? _memoryActiveSlot;
  Future<void> Function()? _memberDeputyExpiryHandler;
  Future<void> Function()? _primarySessionExpiryHandler;
  bool _memberDeputyUnauthorizedHandled = false;
  bool _primaryUnauthorizedHandled = false;

  @override
  Future<String?> readToken() async {
    return readActiveToken();
  }

  @override
  Future<void> writeToken(String token, {bool persist = true}) async {
    _memoryPrimaryToken = token;
    _memoryActiveSlot = ActiveSessionSlot.primary;
    _memberDeputyUnauthorizedHandled = false;
    _primaryUnauthorizedHandled = false;
    if (persist) {
      await _storage.write(key: _accessTokenKey, value: token);
      await _storage.delete(key: _activeSessionKey);
    } else {
      await _storage.delete(key: _accessTokenKey);
      await _storage.delete(key: _activeSessionKey);
    }
  }

  @override
  Future<void> clearToken() async {
    await _clearAllTokens(resetUnauthorizedState: true);
  }

  Future<void> _clearAllTokens({required bool resetUnauthorizedState}) async {
    _memoryPrimaryToken = null;
    _memoryMemberDeputyToken = null;
    _memoryActiveSlot = ActiveSessionSlot.primary;
    if (resetUnauthorizedState) {
      _memberDeputyUnauthorizedHandled = false;
      _primaryUnauthorizedHandled = false;
    }
    await Future.wait<void>(<Future<void>>[
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _memberDeputyTokenKey),
      _storage.delete(key: _activeSessionKey),
    ]);
  }

  @override
  Future<String?> readPrimaryToken() async {
    return _memoryPrimaryToken ?? _storage.read(key: _accessTokenKey);
  }

  @override
  Future<String?> readMemberDeputyToken() async {
    return _memoryMemberDeputyToken ??
        _storage.read(key: _memberDeputyTokenKey);
  }

  @override
  Future<String?> readActiveToken() async {
    final activeSlot = await readActiveSessionSlot();
    if (activeSlot == ActiveSessionSlot.memberDeputy) {
      final delegatedToken = await readMemberDeputyToken();
      if (delegatedToken != null && delegatedToken.isNotEmpty) {
        return delegatedToken;
      }
    }
    return readPrimaryToken();
  }

  @override
  Future<ActiveSessionSlot> readActiveSessionSlot() async {
    if (_memoryActiveSlot case final slot?) return slot;
    final value = await _storage.read(key: _activeSessionKey);
    final slot = value == 'MEMBER_DEPUTY'
        ? ActiveSessionSlot.memberDeputy
        : ActiveSessionSlot.primary;
    _memoryActiveSlot = slot;
    return slot;
  }

  @override
  Future<void> writeMemberDeputyToken(
    String token, {
    required bool persist,
  }) async {
    _memoryMemberDeputyToken = token;
    _memberDeputyUnauthorizedHandled = false;
    if (persist) {
      await _storage.write(key: _memberDeputyTokenKey, value: token);
    } else {
      await _storage.delete(key: _memberDeputyTokenKey);
    }
  }

  @override
  Future<void> activateMemberDeputy({required bool persist}) async {
    _memoryActiveSlot = ActiveSessionSlot.memberDeputy;
    _memberDeputyUnauthorizedHandled = false;
    if (persist) {
      await _storage.write(key: _activeSessionKey, value: 'MEMBER_DEPUTY');
    } else {
      await _storage.delete(key: _activeSessionKey);
    }
  }

  @override
  Future<void> clearMemberDeputyToken() async {
    await _clearMemberDeputySlot(resetUnauthorizedState: true);
  }

  Future<void> _clearMemberDeputySlot({
    required bool resetUnauthorizedState,
  }) async {
    _memoryMemberDeputyToken = null;
    _memoryActiveSlot = ActiveSessionSlot.primary;
    if (resetUnauthorizedState) _memberDeputyUnauthorizedHandled = false;
    await Future.wait<void>(<Future<void>>[
      _storage.delete(key: _memberDeputyTokenKey),
      _storage.delete(key: _activeSessionKey),
    ]);
  }

  @override
  Future<bool> handleUnauthorized({
    String? requestToken,
    bool primaryTokenOnly = false,
  }) async {
    final primaryToken = await readPrimaryToken();
    final memberDeputyToken = await readMemberDeputyToken();
    if (primaryTokenOnly) {
      if (requestToken != null && requestToken != primaryToken) return true;
      return _handlePrimaryUnauthorized(requestToken: requestToken);
    }

    final activeSlot = await readActiveSessionSlot();
    final activeToken = activeSlot == ActiveSessionSlot.memberDeputy
        ? memberDeputyToken
        : primaryToken;
    if (requestToken != null && requestToken != activeToken) {
      // A response from a request started before a mode/token change must not
      // expire the session that is active now.
      if (requestToken == primaryToken) {
        return _handlePrimaryUnauthorized(requestToken: requestToken);
      }
      return true;
    }

    if (activeSlot != ActiveSessionSlot.memberDeputy) {
      return _handlePrimaryUnauthorized(requestToken: requestToken);
    }
    if (_memberDeputyUnauthorizedHandled) return true;

    // Multiple in-flight delegated requests can fail with 401 together. Once
    // the first response has restored the primary slot, the remaining
    // responses must not clear the primary token as well.
    _memberDeputyUnauthorizedHandled = true;
    await _clearMemberDeputySlot(resetUnauthorizedState: false);
    final handler = _memberDeputyExpiryHandler;
    if (handler != null) await handler();
    return true;
  }

  Future<bool> _handlePrimaryUnauthorized({String? requestToken}) async {
    if (_primaryUnauthorizedHandled) return true;
    final primaryToken = await readPrimaryToken();
    if (requestToken != null && requestToken != primaryToken) return true;
    if (primaryToken == null || primaryToken.isEmpty) return true;

    _primaryUnauthorizedHandled = true;
    await _clearAllTokens(resetUnauthorizedState: false);
    final handler = _primarySessionExpiryHandler;
    if (handler != null) await handler();
    return true;
  }

  @override
  void setMemberDeputyExpiryHandler(Future<void> Function()? handler) {
    _memberDeputyExpiryHandler = handler;
  }

  @override
  void setPrimarySessionExpiryHandler(Future<void> Function()? handler) {
    _primarySessionExpiryHandler = handler;
  }
}

final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SessionTokenStorage(),
);
