import 'package:flutter/material.dart';

import '../profile/profile_models.dart';
import 'post_models.dart';

/// Use the existing protected profile route and its relationship actions.
class PostAuthorLink extends StatelessWidget {
  const PostAuthorLink({
    super.key,
    required this.author,
    required this.child,
    this.enabled = true,
  });

  final PostAuthor author;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || author.id == null) return child;
    return Semantics(
      button: true,
      label: 'Xem hồ sơ ${author.name}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.of(context)
              .pushNamed(ProfileRoutes.user, arguments: author.id.toString());
        },
        child: child,
      ),
    );
  }
}
