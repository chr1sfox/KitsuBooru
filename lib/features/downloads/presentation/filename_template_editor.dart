import 'package:flutter/material.dart';

import '../../../core/booru/booru.dart';
import '../../settings/presentation/device_qa_labels.dart';
import '../utils/filename_template_renderer.dart';

/// The same renderer and token contract used for real download filenames.
class FilenameTemplateEditor extends StatelessWidget {
  const FilenameTemplateEditor({
    super.key,
    required this.controller,
    required this.label,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final String label;
  final bool autofocus;

  static const _sample = BooruPost(
    postId: '12698557',
    md5: '4d40e01b',
    originalUrl: 'https://media.example.test/sample.jpg',
    mediaFormat: 'jpg',
    rating: PostRating.general,
    tags: ['sample_artist', 'sample_character', 'sample_series'],
    tagCategories: {
      'sample_artist': TagCategory.artist,
      'sample_character': TagCategory.character,
      'sample_series': TagCategory.copyright,
    },
  );

  void _insert(String token) {
    final value = controller.value;
    final selection = value.selection;
    final valid = selection.isValid && selection.end <= value.text.length;
    final start = valid ? selection.start : value.text.length;
    final end = valid ? selection.end : value.text.length;
    _replace(value.text.replaceRange(start, end, token), start + token.length);
  }

  void _replace(String text, int cursor) {
    if (text.length > 512) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = DeviceQaLabels.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('filenameTemplateInput'),
          controller: controller,
          autofocus: autofocus,
          maxLength: 512,
          decoration: InputDecoration(labelText: label),
        ),
        const SizedBox(height: 8),
        Text(l.filenameVariables, style: theme.textTheme.titleSmall),
        Text(l.filenameVariablesHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final token in const [
            'site', 'profile', 'id', 'md5', 'artist', 'character',
            'copyright', 'rating', 'ext',
          ])
            ActionChip(
              key: ValueKey('filename-token-$token'),
              tooltip: l.filenameVariableDescription(token),
              label: Text('{$token}'),
              onPressed: () => _insert('{$token}'),
            ),
        ]),
        const SizedBox(height: 16),
        Text(l.filenamePresets, style: theme.textTheme.titleSmall),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final preset in const [
            '{site}_{id}.{ext}',
            '{site}_{artist}_{id}.{ext}',
            '{site}_{id}_{md5}.{ext}',
          ])
            ActionChip(
              key: ValueKey('filename-preset-$preset'),
              label: Text(preset),
              onPressed: () => _replace(preset, preset.length),
            ),
        ]),
        const SizedBox(height: 16),
        Text(l.filenamePreview, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              const FilenameTemplateRenderer().render(
                template: value.text, post: _sample,
                site: 'Danbooru', profile: 'Sample',
              ),
              key: const ValueKey('filenamePreview'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
