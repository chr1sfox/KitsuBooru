import 'package:flutter/material.dart';
import '../../../core/database/kitsu_database.dart';
import 'profile_editor_screen.dart';

/// Supplied at the application boundary from the generated localization.
class ProfilesLabels {
  const ProfilesLabels(
      {required this.title,
      required this.add,
      required this.edit,
      required this.name,
      required this.site,
      required this.customSite,
      required this.url,
      required this.engine,
      required this.auth,
      required this.login,
      required this.secret,
      required this.show,
      required this.hide,
      required this.tags,
      required this.save,
      required this.cancel,
      required this.delete,
      required this.duplicate,
      required this.test,
      required this.success,
      required this.failure,
      required this.error});
  final String title,
      add,
      edit,
      name,
      site,
      customSite,
      url,
      engine,
      auth,
      login,
      secret,
      show,
      hide,
      tags,
      save,
      cancel,
      delete,
      duplicate,
      test,
      success,
      failure,
      error;
}

class ProfileEditorDialog extends StatelessWidget {
  const ProfileEditorDialog({super.key, required this.labels, this.profile});
  final ProfilesLabels labels;
  final Profile? profile;
  @override
  Widget build(BuildContext context) =>
      ProfileEditorScreen(labels: labels, profile: profile);
}
