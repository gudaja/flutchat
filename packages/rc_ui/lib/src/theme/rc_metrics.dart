import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

/// Profil wejścia: mysz i klawiatura albo dotyk (§1.3 specyfikacji).
enum RcInputProfile { desktop, touch }

/// Wymiary interfejsu w px logicznych przy `uiScale = 1`.
///
/// `desktop` to pomiar DOM klienta web (docs/design/ekrany.md §4), `touch`
/// różnice z klienta mobilnego (§6). Ramki i promienie się nie skalują, tak jak
/// w CSS fuselage, gdzie są w px, a reszta w rem.
enum RcDim {
  // Nawigacja
  topBarHeight(45),
  topBarPaddingV(8),
  topBarPaddingH(16),
  // Pole „Search rooms” w navbarze przy 1400 (ekrany.md §4).
  topBarSearchMaxWidth(622),
  sidebarWidth(280),
  sidebarWidthXxl(320),
  sidebarWidthXxxl(336),
  groupHeaderHeight(30),
  groupHeaderPaddingV(4),
  groupHeaderPaddingH(12),
  // Wartości dotykowe z klienta RN; medium 64 to nasza wartość pośrednia.
  roomRowCondensed(28, touch: 52),
  roomRowMedium(36, touch: 64),
  roomRowExtended(44, touch: 76),
  roomAvatarCondensed(20, touch: 36),
  roomAvatarMedium(28, touch: 36),
  roomAvatarExtended(36),
  roomRowPaddingV(4),
  roomRowPaddingH(12, touch: 16),
  roomRowGap(4, touch: 8),
  roomRowGapExtended(8),
  roomRowMenu(20),
  roomHeaderHeight(44),
  // Nagłówek pokoju: wcięcie jak wiersz wiadomości, awatar 28 jak
  // `HeaderAvatar` (`size='x28'`) w oryginale.
  roomHeaderPaddingH(24, touch: 12),
  roomHeaderAvatar(28),

  // Przyciski i ikony
  iconButtonSize(28),
  iconSize(20),
  // Obszar trafienia: na desktopie równy elementowi, na dotyku co najmniej 48.
  minTapTarget(0, touch: 48),
  buttonHeightLarge(40),
  buttonHeightMedium(32),
  buttonHeightSmall(28),
  // Padding wewnątrz ramki 1 px: fuselage liczy padding(16/12/8) − 2px
  // (Button.styles.scss), DOM „View thread” potwierdza 6 dla 28.
  buttonPaddingLarge(14),
  buttonPaddingMedium(10),
  buttonPaddingSmall(6),
  // Minimalna szerokość to dwie wysokości (Button.styles.scss).
  buttonMinWidthLarge(80),
  buttonMinWidthMedium(64),
  buttonMinWidthSmall(56),
  // Mały przycisk ikony jak `mini` w fuselage (np. menu wiersza 20×20).
  iconButtonSizeSmall(20),
  iconSizeSmall(16),

  // Małe elementy
  badgeSize(16),
  badgePaddingV(2),
  badgePaddingH(4),
  statusBullet(12),
  statusBulletSmall(8),
  tagHeight(18),
  tagPaddingV(2),
  tagPaddingH(4),
  bubbleHeight(20),
  // Kropka `RcBadge.small` (nieprzeczytany wątek) i padding dymka dnia
  // (wycinek separator-dnia: 20 wysokości, 8 po bokach).
  badgeSmallSize(8),
  bubblePaddingV(2),
  bubblePaddingH(8),

  // Pola i przełączniki
  inputHeight(40),
  inputHeightSmall(28),
  inputPaddingH(16),
  toggleWidth(36),
  toggleHeight(18),
  checkboxSize(20),
  // Odstępy etykieta–pole i pole–opis zmierzone na wzorcu pole-tekstowe-fokus.
  fieldLabelGap(8),
  fieldHintGap(4),
  // Kółko przełącznika: 14 w torze 18, po 2 px odstępu (wzorzec toggle).
  toggleThumb(14),
  // Pole szukania w navbarze: tekst 8 px od ramki (zrzut 06).
  inputPaddingHSmall(8),

  // Menu, modal, tooltip, karta
  menuItemHeight(28, touch: 48),
  menuMinWidth(150),
  modalWidth(640),
  // Wzorzec modal: 24 od ramki do tytułu i od przycisków do dołu. Wcześniejsze
  // „ok. 40” z DOM obejmowało margines 16 wokół okna (modalMarginNarrow).
  modalPaddingV(24),
  modalPaddingH(24),
  modalMarginNarrow(16),
  tooltipPaddingV(4),
  tooltipPaddingH(8),
  cardPadding(20),
  // Menu (wzorce menu-utworz, menu-akcji-wiadomosci): 12 nad pierwszą
  // i pod ostatnią pozycją, wcięcie 12, ikona i tekst co 4.
  menuPaddingV(12),
  menuItemPaddingH(12),
  menuItemGap(4),
  menuAnchorGap(4),
  menuScreenMargin(8),
  // Uchwyt arkusza od dołu (klient RN: obszar 28).
  sheetHandleArea(28),
  sheetHandleWidth(32),
  sheetHandleThickness(4, scales: false),
  modalHeaderGap(24),
  modalButtonGap(8),
  tooltipAnchorGap(4),
  tooltipMaxWidth(240),
  // Karta Home: tytuł, treść i przyciski co 24 (wzorzec karta-home).
  cardGap(24),

  // Wiadomości
  messagePaddingV(4),
  messagePaddingH(24, touch: 12),
  messageAvatar(36),
  messageAvatarGap(8),
  messageHeaderHeight(20),
  messageMinHeight(52),
  messageSequentialMinHeight(32),
  // Krycie treści oczekującej na wysłanie (`Messages.styles.scss`).
  messagePendingOpacity(0.4, scales: false),
  // Inicjał awatara bez zdjęcia: `font-size` = bok / 1,6 w SVG serwera.
  avatarInitialRatio(0.625, scales: false),
  // Awatar wiadomości systemowej (`size='x18'` w `SystemMessage.tsx`).
  systemMessageAvatar(18),
  hoverToolbarWidth(162),
  hoverToolbarHeight(34),
  dayDividerHeight(36),
  reactionHeight(22),
  reactionGap(4),
  linkPreviewWidth(368),
  // Treść wiadomości (WYG-14): pomiar DOM i wycinków wzorców.
  inlineCodePaddingV(0.8),
  inlineCodePaddingH(3.2),
  codeBlockPadding(13),
  quotePaddingH(8),
  // Wcięcie listy: znacznik i odstęp przed tekstem punktu (1.5em przy p2).
  listIndent(22),
  tableCellPaddingV(4),
  tableCellPaddingH(8),
  tableCellMaxWidth(320),
  taskCheckbox(16),
  // Dymek reakcji 36×22 z licznikiem 1 (wycinek `reakcja`): ramka 1,
  // odstęp 6 od ramki, emoji 14, odstęp 3 do licznika.
  reactionPaddingH(6),
  reactionEmoji(14),
  reactionContentGap(3),
  linkPreviewImageHeight(191),
  linkPreviewPaddingV(10),
  linkPreviewPaddingH(16),
  threadSummaryGap(8),
  // Obraz w wiadomości: w granicach miniatury serwera 480×360, bez wymiarów
  // kwadrat 200 (min. wysokość obrazu w kliencie RN).
  attachmentImageMaxWidth(480),
  attachmentImageMaxHeight(360),
  attachmentImageFallback(200),
  // Rozmycie podglądu `image_preview`, zanim przyjdzie obraz.
  imagePreviewBlur(8, scales: false),
  // Ikona typu w karcie pliku (`MessageGenericPreviewIcon`).
  filePreviewIcon(32),
  // Kafelek podglądu wyników komendy nad polem (`ComposerBoxPopupPreview`).
  commandPreviewItem(96),

  // Kompozytor
  composerFooterHeight(112),
  composerFrameHeight(90),
  composerPaddingH(24),
  composerMinHeight(52, touch: 48),
  composerMaxHeight(200),
  composerToolbarHeight(28),

  // Panele
  contextPanelWidth(380),
  contextPanelHeaderHeight(44),
  memberRowHeight(36),
  memberAvatar(28),
  emojiPickerWidth(340),
  emojiPickerHeight(480),
  emojiSize(20),
  emojiButtonTouch(44),
  // Okienko rozmowy wideo (`VideoConfPopup`: 24 wewnątrz, do 276 szerokości, 40 od
  // krawędzi okna, awatar pokoju 40) i wiadomość rozmowy (`VideoConfMessage`: do 345,
  // ikona stanu w kwadracie 28).
  videoConfPopupWidth(276),
  videoConfPopupMargin(40),
  videoConfPopupAvatar(40),
  videoConfMessageWidth(345),
  videoConfIcon(28),

  // Promienie (tokens.json -> border.radius)
  radiusNone(0, scales: false),
  radiusDefault(1, scales: false),
  radiusSmall(2, scales: false),
  radiusMedium(4, scales: false),
  radiusLarge(8, scales: false),
  radiusExtraLarge(20, scales: false),
  radiusFull(9999, scales: false),

  // Ramki (tokens.json -> border.width)
  borderDefault(1, scales: false),
  borderMedium(2, scales: false),
  borderLarge(4, scales: false),
  borderExtraLarge(8, scales: false),
  focusRingWidth(2, scales: false);

  const RcDim(this.desktop, {double? touch, this.scales = true})
    : touch = touch ?? desktop;

  final double desktop;
  final double touch;

  /// Czy wymiar rośnie z preferencją rozmiaru czcionki (`uiScale`).
  final bool scales;
}

/// Progi szerokości okna z `fuselage-tokens/src/breakpoints.json`.
///
/// Nie skalują się: w oryginale są w `em` liczonych od czcionki przeglądarki.
abstract final class RcBreakpoints {
  static const double sm = 600;
  static const double md = 768;
  static const double lg = 1024;
  static const double xl = 1280;
  static const double xxl = 1600;
  static const double xxxl = 1920;
}

/// Wymiary motywu: profil desktop albo touch, przemnożone przez `uiScale`.
@immutable
final class RcMetrics extends ThemeExtension<RcMetrics> {
  RcMetrics._(this.profile, this.scale, Map<RcDim, double> values)
    : _values = Map.unmodifiable(values);

  /// Profil myszy i klawiatury (desktop, web).
  factory RcMetrics.desktop() => RcMetrics._(RcInputProfile.desktop, 1, {
    for (final d in RcDim.values) d: d.desktop,
  });

  /// Profil dotykowy (Android, iOS).
  factory RcMetrics.touch() => RcMetrics._(RcInputProfile.touch, 1, {
    for (final d in RcDim.values) d: d.touch,
  });

  factory RcMetrics.forProfile(RcInputProfile profile) => switch (profile) {
    RcInputProfile.desktop => RcMetrics.desktop(),
    RcInputProfile.touch => RcMetrics.touch(),
  };

  /// Wymiary z najbliższego [Theme].
  static RcMetrics of(BuildContext context) =>
      Theme.of(context).extension<RcMetrics>() ??
      (throw FlutterError('Brak RcMetrics w motywie: użyj buildThemeData.'));

  final RcInputProfile profile;

  /// Łączna skala zastosowana przez [scaled].
  final double scale;

  final Map<RcDim, double> _values;

  double operator [](RcDim d) => _values[d]!;

  bool get isTouch => profile == RcInputProfile.touch;

  /// Odstęp fuselage `xN` (N px przy skali 1).
  double spacing(double n) => n * scale;

  /// Wymiary przemnożone przez [factor] (preferencja rozmiaru czcionki, §2.7).
  RcMetrics scaled(double factor) => RcMetrics._(profile, scale * factor, {
    for (final MapEntry(key: d, value: v) in _values.entries)
      d: d.scales ? v * factor : v,
  });

  // Nawigacja
  double get topBarHeight => this[RcDim.topBarHeight];
  EdgeInsets get topBarPadding =>
      _sym(RcDim.topBarPaddingV, RcDim.topBarPaddingH);
  double get topBarSearchMaxWidth => this[RcDim.topBarSearchMaxWidth];
  double get sidebarWidth => this[RcDim.sidebarWidth];
  double get sidebarWidthXxl => this[RcDim.sidebarWidthXxl];
  double get sidebarWidthXxxl => this[RcDim.sidebarWidthXxxl];
  double get groupHeaderHeight => this[RcDim.groupHeaderHeight];
  EdgeInsets get groupHeaderPadding =>
      _sym(RcDim.groupHeaderPaddingV, RcDim.groupHeaderPaddingH);
  double get roomRowCondensed => this[RcDim.roomRowCondensed];
  double get roomRowMedium => this[RcDim.roomRowMedium];
  double get roomRowExtended => this[RcDim.roomRowExtended];
  double get roomAvatarCondensed => this[RcDim.roomAvatarCondensed];
  double get roomAvatarMedium => this[RcDim.roomAvatarMedium];
  double get roomAvatarExtended => this[RcDim.roomAvatarExtended];
  EdgeInsets get roomRowPadding =>
      _sym(RcDim.roomRowPaddingV, RcDim.roomRowPaddingH);
  double get roomRowGap => this[RcDim.roomRowGap];
  double get roomRowGapExtended => this[RcDim.roomRowGapExtended];
  double get roomRowMenu => this[RcDim.roomRowMenu];
  double get roomHeaderHeight => this[RcDim.roomHeaderHeight];
  double get roomHeaderPaddingH => this[RcDim.roomHeaderPaddingH];
  double get roomHeaderAvatar => this[RcDim.roomHeaderAvatar];

  // Przyciski i ikony
  double get iconButtonSize => this[RcDim.iconButtonSize];
  double get iconSize => this[RcDim.iconSize];
  double get minTapTarget => this[RcDim.minTapTarget];
  double get buttonHeightLarge => this[RcDim.buttonHeightLarge];
  double get buttonHeightMedium => this[RcDim.buttonHeightMedium];
  double get buttonHeightSmall => this[RcDim.buttonHeightSmall];
  double get buttonPaddingLarge => this[RcDim.buttonPaddingLarge];
  double get buttonPaddingMedium => this[RcDim.buttonPaddingMedium];
  double get buttonPaddingSmall => this[RcDim.buttonPaddingSmall];
  double get buttonMinWidthLarge => this[RcDim.buttonMinWidthLarge];
  double get buttonMinWidthMedium => this[RcDim.buttonMinWidthMedium];
  double get buttonMinWidthSmall => this[RcDim.buttonMinWidthSmall];
  double get iconButtonSizeSmall => this[RcDim.iconButtonSizeSmall];
  double get iconSizeSmall => this[RcDim.iconSizeSmall];

  // Małe elementy
  double get badgeSize => this[RcDim.badgeSize];
  EdgeInsets get badgePadding => _sym(RcDim.badgePaddingV, RcDim.badgePaddingH);
  double get statusBullet => this[RcDim.statusBullet];
  double get statusBulletSmall => this[RcDim.statusBulletSmall];
  double get tagHeight => this[RcDim.tagHeight];
  EdgeInsets get tagPadding => _sym(RcDim.tagPaddingV, RcDim.tagPaddingH);
  double get bubbleHeight => this[RcDim.bubbleHeight];
  double get badgeSmallSize => this[RcDim.badgeSmallSize];
  EdgeInsets get bubblePadding =>
      _sym(RcDim.bubblePaddingV, RcDim.bubblePaddingH);

  // Pola i przełączniki
  double get inputHeight => this[RcDim.inputHeight];
  double get inputHeightSmall => this[RcDim.inputHeightSmall];
  double get inputPaddingH => this[RcDim.inputPaddingH];
  double get toggleWidth => this[RcDim.toggleWidth];
  double get toggleHeight => this[RcDim.toggleHeight];
  double get checkboxSize => this[RcDim.checkboxSize];
  double get fieldLabelGap => this[RcDim.fieldLabelGap];
  double get fieldHintGap => this[RcDim.fieldHintGap];
  double get toggleThumb => this[RcDim.toggleThumb];
  double get inputPaddingHSmall => this[RcDim.inputPaddingHSmall];

  // Menu, modal, tooltip, karta
  double get menuItemHeight => this[RcDim.menuItemHeight];
  double get menuMinWidth => this[RcDim.menuMinWidth];
  double get modalWidth => this[RcDim.modalWidth];
  EdgeInsets get modalPadding => _sym(RcDim.modalPaddingV, RcDim.modalPaddingH);
  double get modalMarginNarrow => this[RcDim.modalMarginNarrow];
  EdgeInsets get tooltipPadding =>
      _sym(RcDim.tooltipPaddingV, RcDim.tooltipPaddingH);
  double get cardPadding => this[RcDim.cardPadding];
  double get menuPaddingV => this[RcDim.menuPaddingV];
  double get menuItemPaddingH => this[RcDim.menuItemPaddingH];
  double get menuItemGap => this[RcDim.menuItemGap];
  double get menuAnchorGap => this[RcDim.menuAnchorGap];
  double get menuScreenMargin => this[RcDim.menuScreenMargin];
  double get sheetHandleArea => this[RcDim.sheetHandleArea];
  double get sheetHandleWidth => this[RcDim.sheetHandleWidth];
  double get sheetHandleThickness => this[RcDim.sheetHandleThickness];
  double get modalHeaderGap => this[RcDim.modalHeaderGap];
  double get modalButtonGap => this[RcDim.modalButtonGap];
  double get tooltipAnchorGap => this[RcDim.tooltipAnchorGap];
  double get tooltipMaxWidth => this[RcDim.tooltipMaxWidth];
  double get cardGap => this[RcDim.cardGap];

  // Wiadomości
  EdgeInsets get messagePadding =>
      _sym(RcDim.messagePaddingV, RcDim.messagePaddingH);
  double get messageAvatar => this[RcDim.messageAvatar];
  double get messageAvatarGap => this[RcDim.messageAvatarGap];
  double get messageHeaderHeight => this[RcDim.messageHeaderHeight];
  double get messageMinHeight => this[RcDim.messageMinHeight];
  double get messageSequentialMinHeight =>
      this[RcDim.messageSequentialMinHeight];
  double get messagePendingOpacity => this[RcDim.messagePendingOpacity];
  double get avatarInitialRatio => this[RcDim.avatarInitialRatio];
  double get systemMessageAvatar => this[RcDim.systemMessageAvatar];
  double get hoverToolbarWidth => this[RcDim.hoverToolbarWidth];
  double get hoverToolbarHeight => this[RcDim.hoverToolbarHeight];
  double get dayDividerHeight => this[RcDim.dayDividerHeight];
  double get reactionHeight => this[RcDim.reactionHeight];
  double get reactionGap => this[RcDim.reactionGap];
  double get linkPreviewWidth => this[RcDim.linkPreviewWidth];
  EdgeInsets get inlineCodePadding =>
      _sym(RcDim.inlineCodePaddingV, RcDim.inlineCodePaddingH);
  double get codeBlockPadding => this[RcDim.codeBlockPadding];
  double get quotePaddingH => this[RcDim.quotePaddingH];
  double get listIndent => this[RcDim.listIndent];
  EdgeInsets get tableCellPadding =>
      _sym(RcDim.tableCellPaddingV, RcDim.tableCellPaddingH);
  double get tableCellMaxWidth => this[RcDim.tableCellMaxWidth];
  double get taskCheckbox => this[RcDim.taskCheckbox];
  double get reactionPaddingH => this[RcDim.reactionPaddingH];
  double get reactionEmoji => this[RcDim.reactionEmoji];
  double get reactionContentGap => this[RcDim.reactionContentGap];
  double get linkPreviewImageHeight => this[RcDim.linkPreviewImageHeight];
  EdgeInsets get linkPreviewPadding =>
      _sym(RcDim.linkPreviewPaddingV, RcDim.linkPreviewPaddingH);
  double get threadSummaryGap => this[RcDim.threadSummaryGap];
  double get attachmentImageMaxWidth => this[RcDim.attachmentImageMaxWidth];
  double get attachmentImageMaxHeight => this[RcDim.attachmentImageMaxHeight];
  double get attachmentImageFallback => this[RcDim.attachmentImageFallback];
  double get imagePreviewBlur => this[RcDim.imagePreviewBlur];
  double get filePreviewIcon => this[RcDim.filePreviewIcon];
  double get videoConfPopupWidth => this[RcDim.videoConfPopupWidth];
  double get videoConfPopupMargin => this[RcDim.videoConfPopupMargin];
  double get videoConfPopupAvatar => this[RcDim.videoConfPopupAvatar];
  double get videoConfMessageWidth => this[RcDim.videoConfMessageWidth];
  double get videoConfIcon => this[RcDim.videoConfIcon];
  double get commandPreviewItem => this[RcDim.commandPreviewItem];

  // Kompozytor
  double get composerFooterHeight => this[RcDim.composerFooterHeight];
  double get composerFrameHeight => this[RcDim.composerFrameHeight];
  double get composerPaddingH => this[RcDim.composerPaddingH];
  double get composerMinHeight => this[RcDim.composerMinHeight];
  double get composerMaxHeight => this[RcDim.composerMaxHeight];
  double get composerToolbarHeight => this[RcDim.composerToolbarHeight];

  // Panele
  double get contextPanelWidth => this[RcDim.contextPanelWidth];
  double get contextPanelHeaderHeight => this[RcDim.contextPanelHeaderHeight];
  double get memberRowHeight => this[RcDim.memberRowHeight];
  double get memberAvatar => this[RcDim.memberAvatar];
  double get emojiPickerWidth => this[RcDim.emojiPickerWidth];
  double get emojiPickerHeight => this[RcDim.emojiPickerHeight];
  double get emojiSize => this[RcDim.emojiSize];
  double get emojiButtonTouch => this[RcDim.emojiButtonTouch];

  // Promienie i ramki
  double get radiusNone => this[RcDim.radiusNone];
  double get radiusDefault => this[RcDim.radiusDefault];
  double get radiusSmall => this[RcDim.radiusSmall];
  double get radiusMedium => this[RcDim.radiusMedium];
  double get radiusLarge => this[RcDim.radiusLarge];
  double get radiusExtraLarge => this[RcDim.radiusExtraLarge];
  double get radiusFull => this[RcDim.radiusFull];
  double get borderDefault => this[RcDim.borderDefault];
  double get borderMedium => this[RcDim.borderMedium];
  double get borderLarge => this[RcDim.borderLarge];
  double get borderExtraLarge => this[RcDim.borderExtraLarge];
  double get focusRingWidth => this[RcDim.focusRingWidth];

  EdgeInsets _sym(RcDim v, RcDim h) =>
      EdgeInsets.symmetric(vertical: this[v], horizontal: this[h]);

  @override
  RcMetrics copyWith({
    RcInputProfile? profile,
    double? scale,
    Map<RcDim, double>? values,
  }) => RcMetrics._(profile ?? this.profile, scale ?? this.scale, {
    ..._values,
    ...?values,
  });

  /// Różne profile się nie mieszają: do połowy przejścia obowiązuje pierwszy.
  @override
  RcMetrics lerp(RcMetrics? other, double t) {
    if (other == null || identical(this, other)) return this;
    if (other.profile != profile) return t < .5 ? this : other;
    return RcMetrics._(profile, lerpDouble(scale, other.scale, t)!, {
      for (final d in RcDim.values) d: lerpDouble(this[d], other[d], t)!,
    });
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcMetrics &&
          other.profile == profile &&
          other.scale == scale &&
          mapEquals(other._values, _values);

  @override
  int get hashCode => Object.hash(
    profile,
    scale,
    Object.hashAll(RcDim.values.map((d) => _values[d])),
  );
}
