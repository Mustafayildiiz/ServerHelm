import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// Waits for a change of a member, their permissions or an invite and returns whether it
/// worked. [reload] is called when the error says that the screen shows something old.
///
/// A `not_found` may mean that only the member or the invite is gone. So the screen loads
/// again and leaves by itself if it is the server.
Future<bool> showChangeResult(
  BuildContext context,
  Future<bool> result, {
  required VoidCallback reload,
}) async {
  try {
    return await result;
  } on ApiException catch (error) {
    if (!context.mounted) return false;
    showGlassSnackbar(context, error.message, kind: SnackbarKind.error);
    if (const {
      ApiErrorCode.notFound,
      ApiErrorCode.forbidden,
      ApiErrorCode.roleCeiling,
      ApiErrorCode.ownerProtected,
      ApiErrorCode.notOperator,
    }.contains(error.code)) {
      reload();
    }
    return false;
  }
}

/// `Row/Member` of [member], built again only when it changes.
class MemberTile extends StatelessWidget {
  const MemberTile({
    super.key,
    required this.member,
    this.isSelected = false,
    this.onTap,
  });

  final Member member;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Keep(
    value: (
      name: member.displayName,
      email: member.email,
      role: member.role,
      isSelected: isSelected,
      isTappable: onTap != null,
    ),
    builder: (_, value) => MemberRow(
      name: value.name,
      email: value.email,
      role: roleLabel(value.role),
      isOwner: value.role == Role.owner,
      isSelected: value.isSelected,
      onTap: onTap,
    ),
  );
}

/// A short explanation between the controls.
class SharingNote extends StatelessWidget {
  const SharingNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppText.footnote.copyWith(color: context.colors.textSecondary),
  );
}
