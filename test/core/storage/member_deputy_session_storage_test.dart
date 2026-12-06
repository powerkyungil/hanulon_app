import 'package:flutter_test/flutter_test.dart';
import 'package:odin_guild_app/core/storage/token_storage.dart';

void main() {
  test('활성 회원 부주 토큰과 기본 토큰을 별도 슬롯으로 사용한다', () async {
    final storage = _MemorySessionTokenSlots();

    await storage.writeToken('primary-token', persist: true);
    await storage.writeMemberDeputyToken('delegated-token', persist: true);
    await storage.activateMemberDeputy(persist: true);

    expect(await storage.readPrimaryToken(), 'primary-token');
    expect(await storage.readMemberDeputyToken(), 'delegated-token');
    expect(await storage.readActiveToken(), 'delegated-token');

    await storage.clearMemberDeputyToken();

    expect(await storage.readActiveSessionSlot(), ActiveSessionSlot.primary);
    expect(await storage.readActiveToken(), 'primary-token');
  });
}

class _MemorySessionTokenSlots implements TokenStorage, SessionTokenSlots {
  String? primary;
  String? delegated;
  ActiveSessionSlot active = ActiveSessionSlot.primary;

  @override
  Future<void> clearToken() async {
    primary = null;
    delegated = null;
    active = ActiveSessionSlot.primary;
  }

  @override
  Future<String?> readToken() => readActiveToken();

  @override
  Future<void> writeToken(String token, {bool persist = true}) async {
    primary = token;
    active = ActiveSessionSlot.primary;
  }

  @override
  Future<String?> readPrimaryToken() async => primary;

  @override
  Future<String?> readMemberDeputyToken() async => delegated;

  @override
  Future<String?> readActiveToken() async =>
      active == ActiveSessionSlot.memberDeputy ? delegated : primary;

  @override
  Future<ActiveSessionSlot> readActiveSessionSlot() async => active;

  @override
  Future<void> writeMemberDeputyToken(
    String token, {
    required bool persist,
  }) async {
    delegated = token;
  }

  @override
  Future<void> activateMemberDeputy({required bool persist}) async {
    active = ActiveSessionSlot.memberDeputy;
  }

  @override
  Future<void> clearMemberDeputyToken() async {
    delegated = null;
    active = ActiveSessionSlot.primary;
  }

  @override
  Future<bool> handleUnauthorized({
    String? requestToken,
    bool primaryTokenOnly = false,
  }) async {
    if (active != ActiveSessionSlot.memberDeputy) return false;
    await clearMemberDeputyToken();
    return true;
  }

  @override
  void setMemberDeputyExpiryHandler(Future<void> Function()? handler) {}

  @override
  void setPrimarySessionExpiryHandler(Future<void> Function()? handler) {}
}
