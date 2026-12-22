import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/directory/directory_search_cubit.dart';

/// Tekst w miejscu wyników: zachęta przy pustym zapytaniu, „Szukam…” (tylko gdy nie ma
/// jeszcze nic do pokazania), brak wyników albo błąd. Null, gdy wyniki są do pokazania.
/// Przy błędzie i widocznych lokalnych trafieniach też jest tekst: ekran pokazuje go
/// pod nimi razem z przyciskiem ponowienia.
String? directoryStatusText(
  AppLocalizations l10n,
  DirectorySearchState state,
) => switch (state.status) {
  DirectorySearchStatus.idle => l10n.directoryEmptyQuery,
  DirectorySearchStatus.searching when !state.hasResults =>
    l10n.directorySearching,
  DirectorySearchStatus.failed => directorySearchFailureText(
    l10n,
    state.failure ?? const Failure(FailureKind.server),
  ),
  DirectorySearchStatus.ready when !state.hasResults => l10n.directoryNoResults(
    state.query,
  ),
  _ => null,
};

/// „Nie udało się wyszukać.” z powodem.
String directorySearchFailureText(AppLocalizations l10n, Failure failure) =>
    '${l10n.directorySearchFailed} ${failureMessage(l10n, failure)}';

/// „Wybrano 3 osoby”; null, gdy nikogo nie wybrano.
String? directorySelectionText(
  AppLocalizations l10n,
  DirectorySearchState state,
) => state.selected.isEmpty
    ? null
    : l10n.directorySelected(state.selected.length);

/// Informacja o limicie osób w rozmowie grupowej.
String directoryLimitText(AppLocalizations l10n, DirectorySearchState state) =>
    l10n.directoryLimit(state.maxSelected);

/// Komunikat po [OpenDirectFailed]. Przekroczenie limitu na serwerze daje tekst limitu.
String directoryOpenFailureText(
  AppLocalizations l10n,
  Failure failure, {
  required int maxSelected,
}) => switch (failure.code) {
  'error-direct-message-max-user-exceeded' => l10n.directoryLimit(maxSelected),
  _ => '${l10n.directoryOpenFailed} ${failureMessage(l10n, failure)}',
};
