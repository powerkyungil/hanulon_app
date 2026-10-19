import 'deputy_character.dart';

class DeputyAccount {
  const DeputyAccount({
    required this.id,
    required this.username,
    required this.nickname,
    this.activeCharacter,
    this.activeCharacterKey,
  });

  final int id;
  final String username;
  final String nickname;
  final DeputyCharacter? activeCharacter;
  final String? activeCharacterKey;
}
