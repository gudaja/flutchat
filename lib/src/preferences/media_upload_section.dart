import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/location_preference.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:material_ui/material_ui.dart';

/// Sekcja „Wysyłanie zdjęć i filmów” strony preferencji: usuwanie położenia przed wysłaniem
/// (NAP-51). Ustawienie tego urządzenia, jak pobieranie multimediów, więc nie trafia na
/// serwer.
class MediaUploadSection extends StatefulWidget {
  const MediaUploadSection({this.preference, super.key});

  /// Domyślnie [StripLocationPreference.instance].
  final StripLocationPreference? preference;

  @override
  State<MediaUploadSection> createState() => _MediaUploadSectionState();
}

class _MediaUploadSectionState extends State<MediaUploadSection> {
  StripLocationPreference get _preference =>
      widget.preference ?? StripLocationPreference.instance;

  @override
  void initState() {
    super.initState();
    // Wartość z pamięci urządzenia; do tej pory widać domyślną (włączone).
    unawaited(_preference.read());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder<bool>(
      valueListenable: _preference,
      builder: (context, enabled, _) => PreferenceSection(
        title: l10n.preferencesMediaUpload,
        children: [
          PreferenceToggle(
            label: l10n.preferencesStripLocation,
            description: l10n.preferencesStripLocationHint,
            value: enabled,
            onChanged: (on) => unawaited(_preference.set(enabled: on)),
          ),
        ],
      ),
    );
  }
}
