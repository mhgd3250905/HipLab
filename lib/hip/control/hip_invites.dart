enum InviteResult {
  active,
  pending,
  inactive,
  invalid,
  alreadyMember,
  alreadyRedeemed,
  activeInvite,
  rateLimited,
  unavailable,
}

typedef InviteReply = ({InviteResult result, DateTime? expiresAt});

abstract interface class MembershipInvites {
  Future<InviteReply> redeem(String appUserId, String code);
  Future<InviteReply> status(String appUserId);
  void close();
}

final _inviteCode = RegExp(r'^[2-9A-HJ-NP-Z]{8}$');
final _inviteSeparators = RegExp(r'[\s-]+');

String normalizeInviteCode(String text) =>
    text.replaceAll(_inviteSeparators, '').toUpperCase();

bool isValidInviteCode(String normalized) => _inviteCode.hasMatch(normalized);
