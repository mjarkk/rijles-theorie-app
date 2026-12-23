import 'package:flutter/material.dart';

import 'common.dart';

/// Short explanation from the bottom of the screen.
Future<void> showInfoSheet(
  BuildContext context, {
  required IconData icon,
  required Color color,
  required String title,
  required String text,
  String button = 'Begrepen',
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: color),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 20),
          RoadButton(button, onPressed: () => Navigator.of(context).pop()),
        ],
      ),
    ),
  ),
);
