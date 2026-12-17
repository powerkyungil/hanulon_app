import '../../schedule/domain/invasion_server.dart';
import 'vote_participant.dart';

class VoteBoss {
  const VoteBoss({
    required this.id,
    required this.voteKey,
    required this.type,
    required this.region,
    required this.boss,
    required this.spawnTime,
    required this.participants,
    required this.joined,
    required this.isClosed,
    required this.isBlessed,
    required this.isManual,
    required this.isHistory,
    this.invasionServer,
    this.invasionServerName,
  });

  final int? id;
  final String voteKey;
  final String type;
  final String region;
  final String boss;
  final int spawnTime;
  final List<VoteParticipant> participants;
  final bool joined;
  final bool isClosed;
  final bool isBlessed;
  final bool isManual;
  final bool isHistory;

  /// 침공 서버 번호. 침공이 아니면 null.
  final int? invasionServer;

  /// 침공 서버 이름. 삭제된 서버면 null.
  final String? invasionServerName;

  /// 화면에 표시할 침공 서버 이름. 침공이 아니면 null.
  String? get invasionServerLabel => invasionServerDisplayName(
    slot: type == invasionBossType ? invasionServer : null,
    name: invasionServerName,
  );
}
