import 'package:flutter/widgets.dart';

/// Keeps a page above the keyboard (2026-12-21), as a Scaffold would: the
/// course's pages stand in none. Without a keyboard it is not there.
class AboveKeyboard extends StatelessWidget {
  const AboveKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: child,
    ),
  );
}
