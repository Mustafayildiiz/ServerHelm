import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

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
