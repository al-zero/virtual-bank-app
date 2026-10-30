import 'package:flutter/material.dart';

/// Placeholder feedback for buttons whose feature is not built yet.
void showComingSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature is coming soon.'), behavior: SnackBarBehavior.floating));
}
