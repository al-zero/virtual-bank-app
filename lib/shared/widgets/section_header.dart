import 'package:flutter/material.dart';

/// Section title with an optional "Sample" tag and a trailing text action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.sample = false, this.action, this.onAction});

  final String title;
  final bool sample;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Flexible(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium, overflow: TextOverflow.ellipsis),
          ),
          if (sample) ...[const SizedBox(width: 8), const SampleTag()],
          const Spacer(),
          if (action != null)
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: onAction,
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// Marks example data shown until the real API exists.
class SampleTag extends StatelessWidget {
  const SampleTag({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Example data until payments go live',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(6)),
        child: Text(
          'Sample',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onTertiaryContainer),
        ),
      ),
    );
  }
}
