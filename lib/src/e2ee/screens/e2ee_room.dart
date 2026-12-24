import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Szyfrowanie end-to-end włączone na serwerze (`E2E_Enable`).
bool e2eeEnabledOn(ServerSettings settings) => settings.flag('E2E_Enable');

/// Pokój pokazywany jako szyfrowany: serwer z E2EE i pokój z `encrypted` (jak `Encrypted`
/// w nagłówku oryginału).
bool isEncryptedRoom(RoomEntry? entry, ServerSettings settings) =>
    (entry?.room?.encrypted ?? false) && e2eeEnabledOn(settings);

/// Znak szyfrowania w nagłówku pokoju: klucz w kolorze sukcesu z podpowiedzią „Zaszyfrowany”.
class E2eeRoomIndicator extends StatelessWidget {
  const E2eeRoomIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final label = context.l10n.e2eeEncrypted;
    final m = RcMetrics.of(context);
    // Podpowiedź jest też opisem dla czytnika ekranu.
    return RcTooltip(
      message: label,
      child: Icon(
        RcIcons.key,
        size: m.iconSizeSmall,
        color: RcColors.of(context).statusFontOnSuccess,
      ),
    );
  }
}

/// Czy w pokoju można włączyć albo wyłączyć szyfrowanie (`useE2EERoomAction` oryginału):
/// serwer z E2EE, rozmowa bezpośrednia albo grupa prywatna (także zespół i dyskusja),
/// w rozmowie bezpośredniej każdy, w grupie z `edit-room` i `toggle-room-e2e-encryption`,
/// a włączenie tylko z gotowymi kluczami. Wymuszonego szyfrowania grup nie da się wyłączyć.
bool canToggleRoomEncryption({
  required RoomRules rules,
  required ServerSettings settings,
  required E2eState? e2ee,
}) {
  final entry = rules.entry;
  if (entry == null || e2ee == null || !e2eeEnabledOn(settings)) return false;
  final encrypted = entry.room?.encrypted ?? false;
  final permitted = switch (entry.type) {
    RoomType.direct => true,
    RoomType.privateGroup =>
      rules.has('edit-room') && rules.has('toggle-room-e2e-encryption'),
    _ => false,
  };
  final ready = e2ee == E2eState.ready || e2ee == E2eState.savePassword;
  final forced =
      entry.type == RoomType.privateGroup &&
      settings.flag('E2E_Force_Encryption_For_Private_Rooms');
  return permitted && (encrypted ? !forced : ready);
}

/// Czy w pokoju można zresetować klucz szyfrowania (`canResetRoomKey` w `useE2EERoomAction`
/// oryginału, NAP-25): pokój szyfrowany na serwerze z E2EE, moje klucze gotowe, rozmowa
/// bezpośrednia albo `toggle-room-e2e-encryption`, a klucza pokoju nie mam (czekam na niego
/// albo uzgadnianie się nie udało). Z kluczem reset nie jest potrzebny, jak w web.
bool canResetRoomKey({
  required RoomRules rules,
  required ServerSettings settings,
  required E2eState? e2ee,
  required E2eRoomState? roomState,
}) {
  final entry = rules.entry;
  if (entry == null || !isEncryptedRoom(entry, settings)) return false;
  final ready = e2ee == E2eState.ready || e2ee == E2eState.savePassword;
  final permitted =
      entry.type == RoomType.direct || rules.has('toggle-room-e2e-encryption');
  return ready &&
      permitted &&
      (roomState == E2eRoomState.waitingKeys ||
          roomState == E2eRoomState.error);
}

/// Wybór w oknie wyłączania szyfrowania.
enum _DisableChoice { disable, resetKey }

/// Pytanie i zmiana szyfrowania pokoju z komunikatem o wyniku (`EnableE2EEModal`,
/// `BaseDisableE2EEModal` i komunikaty oryginału).
///
/// Z [canResetKey] okno wyłączania ma też, jak w web, propozycję resetu klucza pokoju
/// (`ResetKeysE2EEModal`); bez [canDisable] (wymuszone szyfrowanie) zostaje tylko ona.
Future<void> toggleRoomEncryption(
  BuildContext context, {
  required E2eeCubit cubit,
  required String rid,
  required String roomName,
  required bool encrypted,
  bool canResetKey = false,
  bool canDisable = true,
}) async {
  final l10n = context.l10n;
  final enable = !encrypted;
  final choice = await showRcModal<_DisableChoice>(
    context: context,
    builder: (context) => RcModal(
      title: enable ? l10n.e2eeEnableTitle : l10n.e2eeDisableTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          autofocus: !enable,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (enable || canDisable)
          RcButton(
            variant: enable ? RcButtonVariant.primary : RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, _DisableChoice.disable),
            child: Text(
              enable ? l10n.e2eeEnableConfirm : l10n.e2eeDisableConfirm,
            ),
          ),
      ],
      child: enable || !canResetKey
          ? Text(enable ? l10n.e2eeEnableBody : l10n.e2eeDisableBody)
          : _ResetKeyOffer(
              onReset: () => Navigator.pop(context, _DisableChoice.resetKey),
            ),
    ),
  );
  if (!context.mounted) return;
  if (choice == _DisableChoice.resetKey) {
    return resetRoomKey(context, cubit: cubit, rid: rid);
  }
  if (choice != _DisableChoice.disable) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  String text;
  try {
    await cubit.setRoomEncrypted(rid, encrypted: enable);
    text = enable
        ? l10n.e2eeEnabledForRoom(roomName)
        : l10n.e2eeDisabledForRoom(roomName);
  } on RcApiException catch (error) {
    text = error.code == E2eErrorCodes.encryptedRoomsEnforced
        ? l10n.e2eeEnforced
        : '${l10n.e2eeToggleFailed} ${failureMessage(l10n, Failure.fromRc(error))}';
  } on RcException catch (error) {
    text =
        '${l10n.e2eeToggleFailed} ${failureMessage(l10n, Failure.fromRc(error))}';
  } on E2eException {
    text = l10n.e2eeToggleFailed;
  }
  messenger?.showSnackBar(SnackBar(content: Text(text)));
}

/// Treść okna wyłączania z propozycją resetu klucza (`BaseDisableE2EEModal` z
/// `canResetRoomKey`).
class _ResetKeyOffer extends StatelessWidget {
  const _ResetKeyOffer({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    final type = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(16),
      children: [
        Text(l10n.e2eeDisableBody),
        Text(l10n.e2eeResetRoomKeyHint),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: c.strokeLight),
            borderRadius: BorderRadius.circular(m.radiusMedium),
          ),
          child: Padding(
            padding: EdgeInsets.all(m.spacing(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: m.spacing(8),
              children: [
                Text(l10n.e2eeResetRoomKeyTitle, style: type.h5),
                Text(l10n.e2eeResetRoomKeyDescription, style: type.p2),
                RcButton(
                  variant: RcButtonVariant.secondaryDanger,
                  size: RcButtonSize.small,
                  onPressed: onReset,
                  child: Text(l10n.e2eeResetRoomKeyButton),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Reset klucza pokoju po potwierdzeniu (`ResetKeysE2EEModal` oryginału): nowy klucz
/// dostaje każdy członek, który miał poprzedni (rozdanie po kolejce serwera).
Future<void> resetRoomKey(
  BuildContext context, {
  required E2eeCubit cubit,
  required String rid,
}) async {
  final l10n = context.l10n;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (context) => RcModal(
      title: l10n.e2eeResetRoomKeyTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.e2eeResetRoomKeyTitle),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: RcMetrics.of(context).spacing(16),
        children: [
          Text(l10n.e2eeResetRoomKeyModalBody),
          E2eeWarning(l10n.e2eeResetRoomKeyIrreversible, danger: true),
        ],
      ),
    ),
  );
  if (!(confirmed ?? false) || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  String text;
  try {
    await cubit.resetRoomKey(rid);
    text = l10n.e2eeResetRoomKeyDone;
  } on RcException catch (error) {
    text =
        '${l10n.e2eeResetRoomKeyFailed} ${failureMessage(l10n, Failure.fromRc(error))}';
  } on E2eException {
    text = l10n.e2eeResetRoomKeyFailed;
  }
  messenger?.showSnackBar(SnackBar(content: Text(text)));
}

/// Co zasłania pokój szyfrowany, którego nie da się czytać (`RoomE2EESetup` oryginału).
enum E2eeRoomBlock {
  /// Losowe hasło nie jest jeszcze zapisane.
  savePassword,

  /// Trzeba podać hasło E2E.
  enterPassword,

  /// Pokój ma klucz, ale ja go jeszcze nie dostałem.
  waitingKeys,
}

/// Blokada pokoju jak w oryginale: tylko pokój szyfrowany ([encrypted]) na serwerze z E2EE,
/// gdy serwer nie przyjmuje wiadomości jawnych (`E2E_Allow_Unencrypted_Messages`).
E2eeRoomBlock? e2eeRoomBlock({
  required bool encrypted,
  required ServerSettings settings,
  required E2eState state,
  required E2eRoomState? roomState,
}) {
  if (!encrypted ||
      !e2eeEnabledOn(settings) ||
      settings.flag('E2E_Allow_Unencrypted_Messages')) {
    return null;
  }
  return switch (state) {
    E2eState.savePassword => E2eeRoomBlock.savePassword,
    E2eState.enterPassword => E2eeRoomBlock.enterPassword,
    _ when roomState == E2eRoomState.waitingKeys => E2eeRoomBlock.waitingKeys,
    _ => null,
  };
}

/// Pokój szyfrowany bez dostępu zamiast osi i pola wiadomości: „zapisz hasło”, „podaj hasło”
/// (z przyciskiem otwierającym okno) albo „sprawdź później”, gdy klucz pokoju musi przyjść od
/// innego członka (z ponowną prośbą o klucz). W pozostałych stanach pokazuje [child].
///
/// Pokój i ustawienia bierze z `RoomCubit` i `RoomListCubit` nad sobą.
class E2eeRoomGate extends StatefulWidget {
  const E2eeRoomGate({
    required this.cubit,
    required this.rid,
    required this.child,
    super.key,
  });

  /// Null: konto bez E2EE (zawsze [child]).
  final E2eeCubit? cubit;
  final String rid;
  final Widget child;

  @override
  State<E2eeRoomGate> createState() => _E2eeRoomGateState();
}

class _E2eeRoomGateState extends State<E2eeRoomGate> {
  Future<void> _requestKey(E2eeCubit cubit) async {
    await cubit.requestRoomKey(widget.rid);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(context.l10n.e2eeRoomKeyRequested)));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = widget.cubit;
    final (encrypted, roomName) = context.select<RoomCubit, (bool, String)>((
      room,
    ) {
      final entry = room.state.rules.entry;
      return (
        entry?.room?.encrypted ?? false,
        entry?.title(useRealName: room.state.useRealName) ?? '',
      );
    });
    final settings = context.select<RoomListCubit, ServerSettings>(
      (list) => list.state.settings,
    );
    if (cubit == null || !encrypted || !e2eeEnabledOn(settings)) {
      return widget.child;
    }
    return BlocBuilder<E2eeCubit, E2eeStatus>(
      bloc: cubit,
      buildWhen: (previous, current) => previous.state != current.state,
      builder: (context, status) => _RoomKeyState(
        cubit: cubit,
        rid: widget.rid,
        builder: (context, roomState) {
          final block = e2eeRoomBlock(
            encrypted: encrypted,
            settings: settings,
            state: status.state,
            roomState: roomState,
          );
          if (block == null) return widget.child;
          return E2eeRoomBlockedView(
            block: block,
            roomName: roomName,
            onAction: block == E2eeRoomBlock.waitingKeys
                ? () => unawaited(_requestKey(cubit))
                : () => unawaited(showE2eeDialogFor(context, cubit)),
          );
        },
      ),
    );
  }
}

/// Ekran zasłaniający pokój: ikona, tytuł, opis i przycisk.
class E2eeRoomBlockedView extends StatelessWidget {
  const E2eeRoomBlockedView({
    required this.block,
    required this.roomName,
    required this.onAction,
    super.key,
  });

  final E2eeRoomBlock block;
  final String roomName;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (icon, title, subtitle, button) = switch (block) {
      E2eeRoomBlock.savePassword => (
        RcIcons.key,
        l10n.e2eeRoomIsEncrypted(roomName),
        l10n.e2eeRoomSaveToAccess,
        l10n.e2eeSaveTitle,
      ),
      E2eeRoomBlock.enterPassword => (
        RcIcons.key,
        l10n.e2eeRoomIsEncrypted(roomName),
        l10n.e2eeRoomEnterToAccess,
        l10n.e2eeEnterTitle,
      ),
      E2eeRoomBlock.waitingKeys => (
        RcIcons.clock,
        l10n.e2eeRoomCheckBack,
        l10n.e2eeRoomWaitingKeys(roomName),
        l10n.e2eeRoomRequestKey,
      ),
    };
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: m.spacing(12),
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.surfaceTint,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(m.spacing(16)),
                child: Icon(
                  icon,
                  size: m.iconSize * 2,
                  color: c.fontSecondaryInfo,
                ),
              ),
            ),
            Semantics(
              container: true,
              header: true,
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: t.h4.copyWith(color: c.fontTitlesLabels),
              ),
            ),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontSecondaryInfo),
            ),
            RcButton(
              variant: block == E2eeRoomBlock.waitingKeys
                  ? RcButtonVariant.secondary
                  : RcButtonVariant.primary,
              size: RcButtonSize.medium,
              autofocus: true,
              onPressed: onAction,
              child: Text(button),
            ),
          ],
        ),
      ),
    );
  }
}

/// Podpowiedź nad polem wiadomości (`E2EE_Composer_Unencrypted_Message` oryginału): serwer
/// pozwala na wiadomości bez szyfrowania, a pokój szyfrowany nie ma jeszcze gotowego klucza.
/// Oryginał w tej chwili wysłałby wiadomość jawnie; nasz klient nigdy tego nie robi, więc
/// podpowiedź mówi, że wiadomość poczeka i wyjdzie zaszyfrowana. Nie przy edycji ani bez
/// prawa pisania, jak w oryginale.
bool showE2eeUnencryptedHint({
  required bool encrypted,
  required ServerSettings settings,
  required E2eRoomState? roomState,
  required bool editing,
  required bool canPost,
}) =>
    encrypted &&
    e2eeEnabledOn(settings) &&
    settings.flag('E2E_Allow_Unencrypted_Messages') &&
    roomState != null &&
    roomState != E2eRoomState.ready &&
    roomState != E2eRoomState.disabled &&
    !editing &&
    canPost;

/// [showE2eeUnencryptedHint] nad polem wiadomości pokoju albo wątku. Pokój, ustawienia
/// i edycję bierze z `RoomCubit`, `RoomListCubit` i `ComposerCubit` nad sobą.
class E2eeUnencryptedHint extends StatelessWidget {
  const E2eeUnencryptedHint({
    required this.cubit,
    required this.rid,
    super.key,
  });

  /// Null: konto bez E2EE (nic nie pokazuje).
  final E2eeCubit? cubit;
  final String rid;

  @override
  Widget build(BuildContext context) {
    final (encrypted, canPost) = context.select<RoomCubit, (bool, bool)>(
      (room) => (
        room.state.rules.entry?.room?.encrypted ?? false,
        room.state.rules.canPost,
      ),
    );
    final settings = context.select<RoomListCubit, ServerSettings>(
      (list) => list.state.settings,
    );
    final editing = context.select<ComposerCubit, bool>(
      (composer) => composer.state.isEditing,
    );
    final cubit = this.cubit;
    if (cubit == null || !encrypted || !e2eeEnabledOn(settings)) {
      return const SizedBox.shrink();
    }
    return _RoomKeyState(
      cubit: cubit,
      rid: rid,
      builder: (context, roomState) {
        final visible = showE2eeUnencryptedHint(
          encrypted: encrypted,
          settings: settings,
          roomState: roomState,
          editing: editing,
          canPost: canPost,
        );
        if (!visible) return const SizedBox.shrink();
        final c = RcColors.of(context);
        final m = RcMetrics.of(context);
        final t = RcTypography.of(context);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            m.spacing(24),
            m.spacing(4),
            m.spacing(24),
            0,
          ),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  RcIcons.key,
                  size: m.iconSizeSmall,
                  color: c.fontSecondaryInfo,
                ),
                SizedBox(width: m.spacing(4)),
                Expanded(
                  child: Text(
                    context.l10n.e2eeComposerNotReady,
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Stan klucza pokoju z [E2eeCubit.watchRoom]. Strumienia można słuchać tylko raz, więc każde
/// zamontowanie (np. po wyłączeniu i ponownym włączeniu szyfrowania pokoju) bierze nowy.
class _RoomKeyState extends StatefulWidget {
  const _RoomKeyState({
    required this.cubit,
    required this.rid,
    required this.builder,
  });

  final E2eeCubit cubit;
  final String rid;
  final Widget Function(BuildContext context, E2eRoomState? state) builder;

  @override
  State<_RoomKeyState> createState() => _RoomKeyStateState();
}

class _RoomKeyStateState extends State<_RoomKeyState> {
  late Stream<E2eRoomState?> _room = widget.cubit.watchRoom(widget.rid);

  @override
  void didUpdateWidget(_RoomKeyState oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cubit != widget.cubit || oldWidget.rid != widget.rid) {
      _room = widget.cubit.watchRoom(widget.rid);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<E2eRoomState?>(
    stream: _room,
    builder: (context, room) => widget.builder(context, room.data),
  );
}
