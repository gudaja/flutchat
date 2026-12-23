import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Sekcja „Pobieranie multimediów” strony preferencji (MED-11): ustawienie tego
/// urządzenia, nie konta, więc zostaje tutaj i nie trafia na serwer.
class MediaDownloadSection extends StatelessWidget {
  const MediaDownloadSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final media = context.select<SettingsCubit, MediaAutoDownloadSettings>(
      (cubit) => cubit.state.mediaAutoDownload,
    );
    final settings = context.read<SettingsCubit>();
    final limits = [
      ...mediaAutoDownloadLimits,
      // Wartość spoza listy (np. z innej wersji aplikacji) też ma nazwę w polu.
      if (!mediaAutoDownloadLimits.contains(media.maxBytes)) media.maxBytes,
    ];
    return PreferenceSection(
      title: l10n.preferencesMediaDownload,
      children: [
        PreferenceSelect<MediaAutoDownloadMode>(
          label: l10n.preferencesMediaAutoDownload,
          description: l10n.preferencesMediaAutoDownloadHint,
          value: media.mode,
          options: [
            (MediaAutoDownloadMode.always, l10n.preferencesMediaAlways),
            (MediaAutoDownloadMode.unmetered, l10n.preferencesMediaUnmetered),
            (MediaAutoDownloadMode.never, l10n.preferencesMediaNever),
          ],
          onChanged: (mode) =>
              settings.setMediaAutoDownload(media.copyWith(mode: mode)),
        ),
        // Menu zwraca null po zamknięciu bez wyboru, więc „bez limitu” to tu 0.
        PreferenceSelect<int>(
          label: l10n.preferencesMediaLimit,
          value: media.maxBytes ?? 0,
          options: [
            for (final limit in limits)
              (
                limit ?? 0,
                limit == null
                    ? l10n.preferencesMediaLimitNone
                    : fileSizeText(l10n.localeName, limit),
              ),
          ],
          // Przy „nigdy” limit nic nie zmienia.
          onChanged: media.mode == MediaAutoDownloadMode.never
              ? null
              : (limit) => settings.setMediaAutoDownload(
                  media.copyWith(maxBytes: () => limit > 0 ? limit : null),
                ),
        ),
      ],
    );
  }
}
