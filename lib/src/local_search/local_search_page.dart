import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/local_search/search_hit_tile.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/panels/lists/message_list_panel.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Adres wiadomości: odpowiedź w wątku spoza kanału w panelu wątku, inna na osi pokoju.
String messageLocation(Message message) {
  final thread = message.threadId;
  final location = thread != null && !message.showInChannel
      ? Routes.roomPanel(message.rid, RoomPanelIds.thread, thread)
      : Routes.room(message.rid);
  return Routes.withMessage(location, message.id);
}

/// Zakres dat na urządzeniu, np. „12 marca 2026”.
String deviceRangeDate(
  AppLocalizations l10n,
  DateTime oldest, {
  MessageDateFormats formats = const MessageDateFormats(),
  LocalTime toLocal = deviceLocalTime,
}) => messageDateText(l10n, CalendarDay.of(toLocal(oldest)), formats: formats);

/// `/szukaj`: szukanie wiadomości we wszystkich pokojach w bazie urządzenia (SRCH-06), jak
/// panel „Szukaj wiadomości” oryginału, ale dla całego konta: pole, filtry osoby, pokoju,
/// daty i plików, zakres dat na urządzeniu i wyniki z wyróżnionymi trafieniami. Wynik
/// prowadzi do wiadomości, także gdy serwer już jej nie ma.
class LocalSearchPage extends StatelessWidget {
  const LocalSearchPage({
    this.initialText,
    this.toLocal = deviceLocalTime,
    super.key,
  });

  /// Tekst z adresu ([Routes.searchParam]).
  final String? initialText;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    return _SearchView(
      key: ObjectKey(account),
      account: account,
      initialText: initialText,
      toLocal: toLocal,
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView({
    required this.account,
    required this.initialText,
    required this.toLocal,
    super.key,
  });

  final Account account;
  final String? initialText;
  final LocalTime toLocal;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  late final MessageSearchCubit _cubit = context.read<MessageSearchCubit>();
  late final _text = TextEditingController(text: _cubit.state.text);
  final _focus = FocusNode(debugLabel: 'Szukaj w wiadomościach');

  void _takeFocus() {
    if (_cubit.takeFocusRequest()) _focus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeFocus();
    });
    final initial = widget.initialText;
    if (initial != null && initial != _cubit.state.text) {
      _text.text = initial;
      _cubit.setText(initial);
    } else if (_cubit.state.status != MessageSearchStatus.idle) {
      // Powrót z wiadomości: wyniki mogły się zmienić (nowe, pobrana historia).
      unawaited(_cubit.refresh());
    }
  }

  @override
  void didUpdateWidget(_SearchView old) {
    super.didUpdateWidget(old);
    final text = widget.initialText;
    if (text != null && text != old.initialText && text != _text.text) {
      _text.text = text;
      _cubit.setText(text);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open(Message message) => context.go(messageLocation(message));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final settings = context.select<RoomListCubit, ServerSettings>(
      (cubit) => cubit.state.settings,
    );
    final formats = MessageDateFormats.fromSettings(settings);
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);
    return BlocListener<MessageSearchCubit, MessageSearchState>(
      listenWhen: (a, b) => a.focusRequests != b.focusRequests,
      listener: (_, _) => _takeFocus(),
      child: RcContextualBar(
        title: l10n.localSearchTitle,
        icon: RcIcons.magnifier,
        onClose: () => context.go(Routes.rooms),
        closeLabel: l10n.close,
        child: !_cubit.available
            ? PanelNotice(text: l10n.localSearchUnavailable)
            : SearchPanelBody(
                header: [
                  RcSearchField(
                    controller: _text,
                    focusNode: _focus,
                    label: l10n.localSearchTitle,
                    placeholder: l10n.localSearchPlaceholder,
                    clearLabel: l10n.localSearchClear,
                    autofocus: !m.isTouch,
                    onChanged: _cubit.setText,
                  ),
                  Text(l10n.localSearchHint, style: note),
                  _Filters(account: widget.account),
                  _Range(formats: formats, toLocal: widget.toLocal),
                ],
                results: _Results(
                  account: widget.account,
                  formats: formats,
                  toLocal: widget.toLocal,
                  onOpen: _open,
                ),
              ),
      ),
    );
  }
}

/// Pole szukania z opisami nad wynikami. W niskim oknie (duży tekst) nagłówek przewija
/// się w górnej połowie, żeby zostało miejsce na wyniki.
class SearchPanelBody extends StatelessWidget {
  const SearchPanelBody({
    required this.header,
    required this.results,
    super.key,
  });

  final List<Widget> header;
  final Widget results;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                m.spacing(16),
                m.spacing(16),
                m.spacing(16),
                m.spacing(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: m.spacing(8),
                children: header,
              ),
            ),
          ),
          Expanded(child: results),
        ],
      ),
    );
  }
}

/// Zakres dat na urządzeniu i stan indeksu; odnośnik do pobrania historii.
class _Range extends StatelessWidget {
  const _Range({required this.formats, required this.toLocal});

  final MessageDateFormats formats;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (oldest, index) = context
        .select<MessageSearchCubit, (DateTime?, SearchIndexState)>(
          (cubit) => (cubit.state.oldest, cubit.state.index),
        );
    final note = t.c1.copyWith(color: c.fontSecondaryInfo);
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          oldest == null
              ? l10n.localSearchRangeEmpty
              : l10n.localSearchRange(
                  deviceRangeDate(
                    l10n,
                    oldest,
                    formats: formats,
                    toLocal: toLocal,
                  ),
                ),
          style: note,
        ),
        if (!index.ready)
          Text(l10n.localSearchIndexing(index.indexed), style: note),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.small,
          onPressed: () => context.go(Routes.deviceHistory),
          child: Text(l10n.localSearchDownload),
        ),
      ],
    );
  }
}

String _dateLabel(AppLocalizations l10n, SearchDateRange range) =>
    switch (range) {
      SearchDateRange.any => l10n.localSearchDateAny,
      SearchDateRange.week => l10n.localSearchDateWeek,
      SearchDateRange.month => l10n.localSearchDateMonth,
      SearchDateRange.year => l10n.localSearchDateYear,
      SearchDateRange.older => l10n.localSearchDateOlder,
      SearchDateRange.custom => l10n.localSearchDateCustom,
    };

/// Etykieta filtra daty; własny zakres z datami w krótkim formacie języka.
String _filterDateLabel(BuildContext context, MessageSearchFilters filters) {
  final l10n = context.l10n;
  final days = filters.days;
  if (filters.date != SearchDateRange.custom || days == null) {
    return _dateLabel(l10n, filters.date);
  }
  final format = MaterialLocalizations.of(context).formatCompactDate;
  return l10n.localSearchDateBetween(format(days.first), format(days.last));
}

/// Wybór własnego zakresu dat (do dziś); null: okno zamknięte bez wyboru.
Future<SearchDays?> _pickDays(BuildContext context, SearchDays? current) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1970),
    lastDate: today,
    initialDateRange: current == null
        ? null
        : DateTimeRange(start: current.first, end: current.last),
  );
  if (range == null) return null;
  return (
    first: DateUtils.dateOnly(range.start),
    last: DateUtils.dateOnly(range.end),
  );
}

/// Filtry: osoba, pokój, data i pliki.
class _Filters extends StatelessWidget {
  const _Filters({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final cubit = context.read<MessageSearchCubit>();
    final filters = context.select<MessageSearchCubit, MessageSearchFilters>(
      (cubit) => cubit.state.filters,
    );
    final useRealName = context.select<RoomListCubit, bool>(
      (cubit) => cubit.state.useRealName,
    );
    void set(MessageSearchFilters next) => unawaited(cubit.setFilters(next));
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(8),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _FilterButton(
          label: l10n.localSearchFilterPerson(
            filters.author?.displayName(useRealName: useRealName) ??
                l10n.localSearchFilterPersonAny,
          ),
          active: filters.author != null,
          onPressed: () async {
            final picked = await _pickPerson(context, account, useRealName);
            if (picked != null) {
              set(filters.copyWith(author: () => picked.value));
            }
          },
        ),
        _FilterButton(
          label: l10n.localSearchFilterRoom(
            filters.room?.name ?? l10n.localSearchFilterRoomAny,
          ),
          active: filters.room != null,
          onPressed: () async {
            final picked = await _pickRoom(context, useRealName);
            if (picked != null) set(filters.copyWith(room: () => picked.value));
          },
        ),
        Builder(
          builder: (button) => _FilterButton(
            label: l10n.localSearchFilterDate(
              _filterDateLabel(button, filters),
            ),
            active: filters.date != SearchDateRange.any,
            onPressed: () async {
              final date = await showRcMenu<SearchDateRange>(
                context: button,
                sections: [
                  RcMenuSection(
                    items: [
                      for (final range in SearchDateRange.values)
                        RcMenuItem(
                          value: range,
                          label: l10n.localSearchFilterDate(
                            _dateLabel(l10n, range),
                          ),
                          icon: range == filters.date ? RcIcons.check : null,
                        ),
                    ],
                  ),
                ],
              );
              if (date == SearchDateRange.custom) {
                if (!button.mounted) return;
                final days = await _pickDays(button, filters.days);
                if (days != null) {
                  set(filters.copyWith(date: date, days: () => days));
                }
              } else if (date != null) {
                set(filters.copyWith(date: date, days: () => null));
              }
            },
          ),
        ),
        RcCheckbox(
          value: filters.files,
          onChanged: (value) => set(filters.copyWith(files: value ?? false)),
          label: Text(l10n.localSearchFilterFiles),
        ),
      ],
    );
  }
}

/// Przycisk filtra z wyborem w oknie (jak `PanelFilter`).
class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return RcButton(
      variant: RcButtonVariant.secondary,
      size: RcButtonSize.medium,
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(4),
        children: [
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          Icon(
            active ? RcIcons.check : RcIcons.chevronDown,
            size: m.iconSizeSmall,
          ),
        ],
      ),
    );
  }
}

/// Wybór w oknie; `value` null to „wszyscy”/„wszystkie”. Null: okno zamknięte bez wyboru.
typedef _Picked<T> = ({T? value});

Future<_Picked<UserRef>?> _pickPerson(
  BuildContext context,
  Account account,
  bool useRealName,
) {
  final l10n = context.l10n;
  final search = account.localSearch;
  return showRcModal<_Picked<UserRef>>(
    context: context,
    builder: (_) => _PickerDialog<UserRef>(
      title: l10n.localSearchPickPerson,
      anyLabel: l10n.localSearchFilterPersonAny,
      load: (text) async {
        if (search == null) return const [];
        try {
          return await search.authors(text: text);
        } on RcException {
          return const [];
        }
      },
      label: (user) => user.displayName(useRealName: useRealName),
      icon: (_) => RcIcons.user,
    ),
  );
}

Future<_Picked<SearchRoom>?> _pickRoom(BuildContext context, bool useRealName) {
  final l10n = context.l10n;
  final rooms = context.read<RoomListCubit>().state.rooms;
  final icons = {for (final entry in rooms) entry.rid: roomTypeIcon(entry)};
  final all = [
    for (final entry in rooms)
      (rid: entry.rid, name: entry.title(useRealName: useRealName)),
  ]..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));
  return showRcModal<_Picked<SearchRoom>>(
    context: context,
    builder: (_) => _PickerDialog<SearchRoom>(
      title: l10n.localSearchPickRoom,
      anyLabel: l10n.localSearchFilterRoomAny,
      load: (text) async {
        final key = searchKey(text.trim());
        return [
          for (final room in all)
            if (searchKey(room.name).contains(key)) room,
        ];
      },
      label: (room) => room.name,
      icon: (room) => icons[room.rid] ?? RcIcons.hash,
    ),
  );
}

/// Okno wyboru z polem szukania: pierwsza pozycja to „wszystkie”, potem pasujące.
class _PickerDialog<T> extends StatefulWidget {
  const _PickerDialog({
    required this.title,
    required this.anyLabel,
    required this.load,
    required this.label,
    required this.icon,
  });

  final String title;
  final String anyLabel;
  final Future<List<T>> Function(String text) load;
  final String Function(T item) label;
  final IconData Function(T item) icon;

  @override
  State<_PickerDialog<T>> createState() => _PickerDialogState<T>();
}

class _PickerDialogState<T> extends State<_PickerDialog<T>> {
  List<T>? _items;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load(''));
  }

  Future<void> _load(String text) async {
    final generation = ++_generation;
    final items = await widget.load(text);
    if (mounted && generation == _generation) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final items = _items;
    void pick(T? value) => Navigator.of(context).pop((value: value));
    return RcModal(
      title: widget.title,
      closeLabel: l10n.close,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RcSearchField(
            label: widget.title,
            placeholder: l10n.localSearchPickSearch,
            clearLabel: l10n.localSearchClear,
            autofocus: true,
            onChanged: (text) => unawaited(_load(text)),
            onSubmitted: (_) {
              if (items case [final first, ...]) pick(first);
            },
          ),
          SizedBox(height: m.spacing(8)),
          RcMenuItemTile(
            item: RcMenuItem<Object?>(
              value: null,
              label: widget.anyLabel,
              icon: RcIcons.squares,
            ),
            onPressed: () => pick(null),
          ),
          if (items == null)
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: const Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.localSearchPickEmpty,
                  style: t.p2.copyWith(color: c.fontSecondaryInfo),
                ),
              ),
            )
          else
            for (final item in items)
              RcMenuItemTile(
                item: RcMenuItem<Object?>(
                  value: item,
                  label: widget.label(item),
                  icon: widget.icon(item),
                ),
                onPressed: () => pick(item),
              ),
        ],
      ),
    );
  }
}

/// Lista wyników z kolejnymi stronami; liczbę wyników ogłasza czytnik ekranu.
class _Results extends StatelessWidget {
  const _Results({
    required this.account,
    required this.formats,
    required this.toLocal,
    required this.onOpen,
  });

  final Account account;
  final MessageDateFormats formats;
  final LocalTime toLocal;
  final ValueChanged<Message> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<MessageSearchCubit>();
    final state = context.watch<MessageSearchCubit>().state;
    final list = context.watch<RoomListCubit>().state;
    final rooms = {for (final entry in list.rooms) entry.rid: entry};
    final Widget body = switch (state.status) {
      MessageSearchStatus.idle => PanelNotice(text: l10n.localSearchStart),
      MessageSearchStatus.loading => const Center(
        child: CircularProgressIndicator(),
      ),
      MessageSearchStatus.failed => PanelNotice(
        text: l10n.localSearchFailed,
        onRetry: cubit.refresh,
      ),
      MessageSearchStatus.ready when state.hits.isEmpty => PanelNotice(
        text: l10n.localSearchEmpty,
      ),
      MessageSearchStatus.ready => PagedList(
        itemCount: state.hits.length,
        hasMore: state.hasMore,
        loadingMore: state.loadingMore,
        failure: state.moreFailed ? const Failure(FailureKind.server) : null,
        onLoadMore: cubit.loadMore,
        itemBuilder: (context, i) {
          final hit = state.hits[i];
          final message = hit.message;
          final entry = rooms[message.rid];
          return SearchHitTile(
            key: ValueKey(message.id),
            message: message,
            highlights: hit.highlights,
            media: account.media,
            roomName:
                entry?.title(useRealName: list.useRealName) ?? message.rid,
            roomIcon: entry == null ? null : roomTypeIcon(entry),
            useRealName: list.useRealName,
            formats: formats,
            toLocal: toLocal,
            onOpen: () => onOpen(message),
          );
        },
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Liczba wyników dla czytnika ekranu po każdym wyszukaniu.
        if (state.status == MessageSearchStatus.ready)
          Semantics(
            liveRegion: true,
            label: state.hasMore
                ? null
                : l10n.localSearchCount(state.hits.length),
            child: const SizedBox.shrink(),
          ),
        Expanded(child: body),
      ],
    );
  }
}
