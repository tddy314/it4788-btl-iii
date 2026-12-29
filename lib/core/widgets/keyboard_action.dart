import 'package:flutter/material.dart';

/// Reserve space for both the action and the IME in the route Scaffold.
class KeyboardAction extends StatelessWidget {
  const KeyboardAction({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        6,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 6,
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    ),
  );
}
