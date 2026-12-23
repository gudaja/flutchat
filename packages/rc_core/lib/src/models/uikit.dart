import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';

// Model UiKit z `@rocket.chat/ui-kit` (Rocket.Chat 9.1.2) w zakresie wiadomości: bloki
// `section`, `divider`, `context`, `actions`, `image`, `input`, `preview`, `video_conf`,
// `callout` (i `conditional`, rozwijany przy odczycie) oraz elementy przycisków, list wyboru,
// menu, daty, godziny, skali, pól tekstowych i przełączników. Inne typy nie
// psują odczytu: zostają jako [UiKitUnknownBlock] i [UiKitUnknownElement] z surowym JSON-em.
// Adresy (przyciski, obrazy, podglądy) przechodzą tylko jako http i https.

/// Adres z UiKit, gdy to bezwzględny http(s) z hostem; inaczej null (np. `javascript:`).
Uri? uiKitSafeUrl(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  return scheme == 'http' || scheme == 'https' ? uri : null;
}

/// `isValidAppId` z ui-kit: identyfikator aplikacji, który może trafić do adresu.
bool isValidUiKitAppId(String? appId) =>
    appId != null && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(appId);

// --- Teksty ----------------------------------------------------------------------------

/// Obiekt tekstu UiKit: [UiKitPlainText] albo [UiKitMarkdown].
///
/// [i18nKey] to klucz tłumaczenia aplikacji (`i18n.key`; web szuka go w przestrzeni
/// `app-<appId>`); bez tłumaczenia pokazuje się [text].
@immutable
sealed class UiKitText {
  const UiKitText(this.text, {this.i18nKey, this.i18nArgs = const {}});

  /// Null, gdy wartość nie jest obiektem tekstu.
  static UiKitText? fromJson(Object? json) {
    if (json is String) return UiKitPlainText(json);
    if (json is! Json || json['text'] is! String) return null;
    final text = json['text']! as String;
    final i18n = json['i18n'];
    final key = i18n is Json && i18n['key'] is String
        ? i18n['key']! as String
        : null;
    final args = <String, String>{
      if (i18n is Json && i18n['args'] is Json)
        for (final MapEntry(:key, :value) in (i18n['args']! as Json).entries)
          if (value is String || value is num) key: '$value',
    };
    return switch (json['type']) {
      'mrkdwn' => UiKitMarkdown(
        text,
        verbatim: json['verbatim'] == true,
        i18nKey: key,
        i18nArgs: args,
      ),
      _ => UiKitPlainText(
        text,
        emoji: json['emoji'] == true,
        i18nKey: key,
        i18nArgs: args,
      ),
    };
  }

  final String text;
  final String? i18nKey;
  final Map<String, String> i18nArgs;

  @override
  bool operator ==(Object other) =>
      other is UiKitText &&
      other.runtimeType == runtimeType &&
      other.text == text &&
      other.i18nKey == i18nKey &&
      _sameMap(other.i18nArgs, i18nArgs);

  @override
  int get hashCode => Object.hash(runtimeType, text, i18nKey);
}

/// `plain_text`: zwykły tekst (kody emoji zamienia się, gdy [emoji]).
final class UiKitPlainText extends UiKitText {
  const UiKitPlainText(
    super.text, {
    this.emoji = false,
    super.i18nKey,
    super.i18nArgs,
  });

  final bool emoji;

  @override
  String toString() => 'UiKitPlainText($text)';
}

/// `mrkdwn`: tekst do rozłożenia parserem markdown (`markdownBlocks` z `rc_core/md.dart`).
final class UiKitMarkdown extends UiKitText {
  const UiKitMarkdown(
    super.text, {
    this.verbatim = false,
    super.i18nKey,
    super.i18nArgs,
  });

  final bool verbatim;

  @override
  String toString() => 'UiKitMarkdown($text)';
}

// --- Opcje i potwierdzenie --------------------------------------------------------------

@immutable
final class UiKitOption {
  const UiKitOption({
    required this.text,
    required this.value,
    this.description,
    this.url,
  });

  static UiKitOption? fromJson(Object? json) {
    if (json is! Json || json['value'] is! String) return null;
    final text = UiKitText.fromJson(json['text']);
    if (text == null) return null;
    final description = UiKitText.fromJson(json['description']);
    return UiKitOption(
      text: text,
      value: json['value']! as String,
      description: description,
      url: uiKitSafeUrl(json['url']),
    );
  }

  final UiKitText text;
  final String value;
  final UiKitText? description;

  /// Adres do otwarcia po wyborze (tylko http i https).
  final Uri? url;

  @override
  bool operator ==(Object other) =>
      other is UiKitOption &&
      other.text == text &&
      other.value == value &&
      other.description == description &&
      other.url == url;

  @override
  int get hashCode => Object.hash(text, value, description, url);

  @override
  String toString() => 'UiKitOption($value)';
}

@immutable
final class UiKitOptionGroup {
  const UiKitOptionGroup({required this.label, required this.options});

  final UiKitText label;
  final List<UiKitOption> options;

  @override
  bool operator ==(Object other) =>
      other is UiKitOptionGroup &&
      other.label == label &&
      _sameList(other.options, options);

  @override
  int get hashCode => Object.hash(label, Object.hashAll(options));
}

/// Okno potwierdzenia przed wysłaniem akcji (`confirm`).
@immutable
final class UiKitConfirmation {
  const UiKitConfirmation({
    required this.title,
    required this.text,
    required this.confirm,
    required this.deny,
    this.danger = false,
  });

  static UiKitConfirmation? fromJson(Object? json) {
    if (json is! Json) return null;
    final title = UiKitText.fromJson(json['title']);
    final text = UiKitText.fromJson(json['text']);
    final confirm = UiKitText.fromJson(json['confirm']);
    final deny = UiKitText.fromJson(json['deny']);
    if (title == null || text == null || confirm == null || deny == null) {
      return null;
    }
    return UiKitConfirmation(
      title: title,
      text: text,
      confirm: confirm,
      deny: deny,
      danger: json['style'] == 'danger',
    );
  }

  final UiKitText title;
  final UiKitText text;
  final UiKitText confirm;
  final UiKitText deny;
  final bool danger;

  @override
  bool operator ==(Object other) =>
      other is UiKitConfirmation &&
      other.title == title &&
      other.text == text &&
      other.confirm == confirm &&
      other.deny == deny &&
      other.danger == danger;

  @override
  int get hashCode => Object.hash(title, text, confirm, deny, danger);
}

// --- Elementy ---------------------------------------------------------------------------

/// Element bloku. Elementy interaktywne mają [actionId]; [appId] i [blockId] dziedziczą
/// z bloku, gdy element ich nie podaje (tak robi renderer web).
@immutable
sealed class UiKitElement {
  const UiKitElement({
    this.appId,
    this.blockId,
    this.actionId,
    this.confirm,
    this.dispatchActionConfig = const [],
  });

  /// Element z JSON-u; [appId] i [blockId] bloku są wartościami domyślnymi.
  static UiKitElement fromJson(Object? json, {String? appId, String? blockId}) {
    if (json is! Json) return const UiKitUnknownElement('', {});
    try {
      return _element(json, appId, blockId);
    } on Object {
      return UiKitUnknownElement(
        json['type'] is String ? json['type']! as String : '',
        json,
      );
    }
  }

  final String? appId;
  final String? blockId;
  final String? actionId;
  final UiKitConfirmation? confirm;

  /// `dispatchActionConfig`: kiedy element w bloku `input` sam wysyła akcję
  /// (`on_item_selected`, `on_character_entered`, `on_enter_pressed`); bez tego tylko
  /// zmienia stan formularza.
  final List<String> dispatchActionConfig;

  /// Element może wysłać akcję do aplikacji.
  bool get isInteractive => actionId != null && isValidUiKitAppId(appId);
}

/// Obiekt tekstu w miejscu elementu (np. w bloku `context`).
final class UiKitTextElement extends UiKitElement {
  const UiKitTextElement(this.text);

  final UiKitText text;

  @override
  bool operator ==(Object other) =>
      other is UiKitTextElement && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

enum UiKitButtonStyle { normal, primary, secondary, danger, warning, success }

/// `button`: z [url] otwiera adres (i też wysyła akcję, jak w web), z [value] wysyła wartość.
final class UiKitButton extends UiKitElement {
  const UiKitButton({
    required this.text,
    this.url,
    this.value,
    this.style = UiKitButtonStyle.normal,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final UiKitText text;
  final Uri? url;
  final String? value;
  final UiKitButtonStyle style;

  @override
  bool operator ==(Object other) =>
      other is UiKitButton &&
      other.text == text &&
      other.url == url &&
      other.value == value &&
      other.style == style &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode =>
      Object.hash(text, url, value, style, appId, blockId, actionId);

  @override
  String toString() => 'UiKitButton(${text.text}, $actionId)';
}

/// `static_select` i `multi_static_select`.
final class UiKitSelect extends UiKitElement {
  const UiKitSelect({
    required this.options,
    this.multiple = false,
    this.placeholder,
    this.optionGroups = const [],
    this.initialValues = const [],
    this.maxSelectItems,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final bool multiple;
  final UiKitText? placeholder;
  final List<UiKitOption> options;
  final List<UiKitOptionGroup> optionGroups;
  final List<String> initialValues;
  final int? maxSelectItems;

  /// Opcje z listy i ze wszystkich grup.
  List<UiKitOption> get allOptions => [
    ...options,
    for (final group in optionGroups) ...group.options,
  ];

  @override
  bool operator ==(Object other) =>
      other is UiKitSelect &&
      other.multiple == multiple &&
      other.placeholder == placeholder &&
      _sameList(other.options, options) &&
      _sameList(other.optionGroups, optionGroups) &&
      _sameList(other.initialValues, initialValues) &&
      other.maxSelectItems == maxSelectItems &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode => Object.hash(
    multiple,
    Object.hashAll(options),
    Object.hashAll(initialValues),
    appId,
    blockId,
    actionId,
  );
}

/// `overflow`: menu z opcjami.
final class UiKitOverflow extends UiKitElement {
  const UiKitOverflow({
    required this.options,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final List<UiKitOption> options;

  @override
  bool operator ==(Object other) =>
      other is UiKitOverflow &&
      _sameList(other.options, options) &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(options), appId, blockId, actionId);
}

/// `datepicker`: data w postaci `rrrr-mm-dd`.
final class UiKitDatePicker extends UiKitElement {
  const UiKitDatePicker({
    this.placeholder,
    this.initialDate,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final UiKitText? placeholder;
  final String? initialDate;

  @override
  bool operator ==(Object other) =>
      other is UiKitDatePicker &&
      other.placeholder == placeholder &&
      other.initialDate == initialDate &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode =>
      Object.hash(placeholder, initialDate, appId, blockId, actionId);
}

/// `time_picker` (`timepicker`): godzina `HH:mm`, opcjonalnie w strefie [timezone] (IANA).
final class UiKitTimePicker extends UiKitElement {
  const UiKitTimePicker({
    this.placeholder,
    this.initialTime,
    this.timezone,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final UiKitText? placeholder;
  final String? initialTime;
  final String? timezone;

  @override
  bool operator ==(Object other) =>
      other is UiKitTimePicker &&
      other.placeholder == placeholder &&
      other.initialTime == initialTime &&
      other.timezone == timezone &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode =>
      Object.hash(placeholder, initialTime, timezone, appId, blockId, actionId);
}

/// `linear_scale`: przyciski z liczbami od [minValue] do [maxValue] (najwyżej
/// [maxButtons], jak w web) z opisami po bokach.
final class UiKitLinearScale extends UiKitElement {
  const UiKitLinearScale({
    this.minValue = 0,
    this.maxValue = 10,
    this.initialValue,
    this.preLabel,
    this.postLabel,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  /// Najwięcej przycisków skali (`MAX_ITEMS` w fuselage-ui-kit).
  static const maxButtons = 100;

  final int minValue;
  final int maxValue;
  final int? initialValue;
  final UiKitText? preLabel;
  final UiKitText? postLabel;

  /// Wartości przycisków: od [minValue], co najmniej jedna, najwyżej [maxButtons].
  List<int> get values => [
    for (var i = 0; i < (maxValue - minValue + 1).clamp(1, maxButtons); i++)
      minValue + i,
  ];

  @override
  bool operator ==(Object other) =>
      other is UiKitLinearScale &&
      other.minValue == minValue &&
      other.maxValue == maxValue &&
      other.initialValue == initialValue &&
      other.preLabel == preLabel &&
      other.postLabel == postLabel &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode => Object.hash(
    minValue,
    maxValue,
    initialValue,
    preLabel,
    postLabel,
    appId,
    blockId,
    actionId,
  );
}

enum UiKitTextInputKind { plain, number, email, url }

/// Pola tekstowe: `plain_text_input`, `number_input`, `email_text_input`, `url_text_input`.
final class UiKitTextInput extends UiKitElement {
  const UiKitTextInput({
    this.kind = UiKitTextInputKind.plain,
    this.placeholder,
    this.initialValue,
    this.multiline = false,
    this.minLength,
    this.maxLength,
    this.decimalAllowed = false,
    this.minValue,
    this.maxValue,
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final UiKitTextInputKind kind;
  final UiKitText? placeholder;
  final String? initialValue;
  final bool multiline;
  final int? minLength;
  final int? maxLength;
  final bool decimalAllowed;
  final String? minValue;
  final String? maxValue;

  @override
  bool operator ==(Object other) =>
      other is UiKitTextInput &&
      other.kind == kind &&
      other.placeholder == placeholder &&
      other.initialValue == initialValue &&
      other.multiline == multiline &&
      other.minLength == minLength &&
      other.maxLength == maxLength &&
      other.decimalAllowed == decimalAllowed &&
      other.minValue == minValue &&
      other.maxValue == maxValue &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode => Object.hash(
    kind,
    placeholder,
    initialValue,
    multiline,
    minLength,
    maxLength,
    appId,
    blockId,
    actionId,
  );
}

enum UiKitToggleKind { toggleSwitch, checkbox, radio }

/// Przełączniki: `toggle_switch`, `checkbox` (`checkboxes`), `radio_button`
/// (`radio_buttons`). Dla [UiKitToggleKind.radio] wybrana jest najwyżej jedna opcja.
final class UiKitToggle extends UiKitElement {
  const UiKitToggle({
    required this.kind,
    required this.options,
    this.initialValues = const [],
    super.appId,
    super.blockId,
    super.actionId,
    super.confirm,
    super.dispatchActionConfig,
  });

  final UiKitToggleKind kind;
  final List<UiKitOption> options;
  final List<String> initialValues;

  @override
  bool operator ==(Object other) =>
      other is UiKitToggle &&
      other.kind == kind &&
      _sameList(other.options, options) &&
      _sameList(other.initialValues, initialValues) &&
      other.appId == appId &&
      other.blockId == blockId &&
      other.actionId == actionId;

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAll(options),
    Object.hashAll(initialValues),
    appId,
    blockId,
    actionId,
  );
}

/// `image` jako element (w `section` i `context`).
final class UiKitImageElement extends UiKitElement {
  const UiKitImageElement({required this.imageUrl, this.altText = ''});

  final Uri imageUrl;
  final String altText;

  @override
  bool operator ==(Object other) =>
      other is UiKitImageElement &&
      other.imageUrl == imageUrl &&
      other.altText == altText;

  @override
  int get hashCode => Object.hash(imageUrl, altText);
}

/// Element, którego typu nie obsługujemy (albo uszkodzony); ekran może go pominąć.
final class UiKitUnknownElement extends UiKitElement {
  const UiKitUnknownElement(this.type, this.json, {super.appId, super.blockId});

  final String type;
  final Json json;

  @override
  String toString() => 'UiKitUnknownElement($type)';
}

// --- Bloki ------------------------------------------------------------------------------

@immutable
sealed class UiKitBlock {
  const UiKitBlock({this.blockId, this.appId});

  /// Blok z JSON-u; nigdy nie rzuca.
  static UiKitBlock fromJson(Object? json) {
    if (json is! Json) return const UiKitUnknownBlock('', {});
    try {
      return _block(json);
    } on Object {
      return UiKitUnknownBlock(
        json['type'] is String ? json['type']! as String : '',
        json,
      );
    }
  }

  final String? blockId;
  final String? appId;
}

final class UiKitSection extends UiKitBlock {
  const UiKitSection({
    this.text,
    this.fields = const [],
    this.accessory,
    super.blockId,
    super.appId,
  });

  final UiKitText? text;
  final List<UiKitText> fields;
  final UiKitElement? accessory;

  @override
  bool operator ==(Object other) =>
      other is UiKitSection &&
      other.text == text &&
      _sameList(other.fields, fields) &&
      other.accessory == accessory &&
      other.blockId == blockId &&
      other.appId == appId;

  @override
  int get hashCode =>
      Object.hash(text, Object.hashAll(fields), accessory, blockId, appId);
}

final class UiKitDivider extends UiKitBlock {
  const UiKitDivider({super.blockId, super.appId});

  @override
  bool operator ==(Object other) =>
      other is UiKitDivider && other.blockId == blockId;

  @override
  int get hashCode => blockId.hashCode;
}

/// `context`: drobny tekst i obrazki ([UiKitTextElement], [UiKitImageElement]).
final class UiKitContext extends UiKitBlock {
  const UiKitContext({required this.elements, super.blockId, super.appId});

  final List<UiKitElement> elements;

  @override
  bool operator ==(Object other) =>
      other is UiKitContext &&
      _sameList(other.elements, elements) &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(Object.hashAll(elements), blockId);
}

final class UiKitActions extends UiKitBlock {
  const UiKitActions({required this.elements, super.blockId, super.appId});

  final List<UiKitElement> elements;

  @override
  bool operator ==(Object other) =>
      other is UiKitActions &&
      _sameList(other.elements, elements) &&
      other.blockId == blockId &&
      other.appId == appId;

  @override
  int get hashCode => Object.hash(Object.hashAll(elements), blockId, appId);
}

final class UiKitImageBlock extends UiKitBlock {
  const UiKitImageBlock({
    required this.imageUrl,
    this.altText = '',
    this.title,
    super.blockId,
    super.appId,
  });

  final Uri imageUrl;
  final String altText;
  final UiKitText? title;

  @override
  bool operator ==(Object other) =>
      other is UiKitImageBlock &&
      other.imageUrl == imageUrl &&
      other.altText == altText &&
      other.title == title &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(imageUrl, altText, title, blockId);
}

final class UiKitInput extends UiKitBlock {
  const UiKitInput({
    required this.label,
    required this.element,
    this.hint,
    this.optional = false,
    super.blockId,
    super.appId,
  });

  final UiKitText label;
  final UiKitElement element;
  final UiKitText? hint;
  final bool optional;

  @override
  bool operator ==(Object other) =>
      other is UiKitInput &&
      other.label == label &&
      other.element == element &&
      other.hint == hint &&
      other.optional == optional &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(label, element, hint, optional, blockId);
}

/// Obrazek bloku `preview` z wymiarami, jeśli serwer je podał.
typedef UiKitPreviewImage = ({Uri url, int? width, int? height});

/// `preview`: karta podglądu (np. linku) z miniaturą albo dużym obrazem.
final class UiKitPreview extends UiKitBlock {
  const UiKitPreview({
    this.title = const [],
    this.description = const [],
    this.thumb,
    this.image,
    this.externalUrl,
    this.footer,
    super.blockId,
    super.appId,
  });

  final List<UiKitText> title;
  final List<UiKitText> description;
  final UiKitPreviewImage? thumb;
  final UiKitPreviewImage? image;
  final Uri? externalUrl;
  final UiKitContext? footer;

  @override
  bool operator ==(Object other) =>
      other is UiKitPreview &&
      _sameList(other.title, title) &&
      _sameList(other.description, description) &&
      other.thumb == thumb &&
      other.image == image &&
      other.externalUrl == externalUrl &&
      other.footer == footer &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(title),
    Object.hashAll(description),
    thumb,
    image,
    externalUrl,
    footer,
    blockId,
  );
}

/// `video_conf`: wiadomość o rozmowie wideo (`callId`); stan rozmowy pobiera się osobno.
final class UiKitVideoConference extends UiKitBlock {
  const UiKitVideoConference({
    required this.callId,
    super.blockId,
    super.appId,
  });

  final String callId;

  @override
  bool operator ==(Object other) =>
      other is UiKitVideoConference &&
      other.callId == callId &&
      other.blockId == blockId &&
      other.appId == appId;

  @override
  int get hashCode => Object.hash(callId, blockId, appId);
}

enum UiKitCalloutVariant { neutral, info, danger, warning, success }

/// `callout`: wyróżniona ramka z tytułem, tekstem i przyciskiem albo menu z boku.
final class UiKitCallout extends UiKitBlock {
  const UiKitCallout({
    required this.text,
    this.title,
    this.variant = UiKitCalloutVariant.neutral,
    this.accessory,
    super.blockId,
    super.appId,
  });

  final UiKitText? title;
  final UiKitText text;
  final UiKitCalloutVariant variant;

  /// Przycisk albo menu `overflow`.
  final UiKitElement? accessory;

  @override
  bool operator ==(Object other) =>
      other is UiKitCallout &&
      other.title == title &&
      other.text == text &&
      other.variant == variant &&
      other.accessory == accessory &&
      other.blockId == blockId &&
      other.appId == appId;

  @override
  int get hashCode => Object.hash(title, text, variant, accessory, blockId);
}

/// Silnik, w którego imieniu klient rozwija bloki `conditional` (`engine` w web).
const uiKitEngine = 'rocket.chat';

/// Blok nieobsługiwanego typu albo uszkodzony.
final class UiKitUnknownBlock extends UiKitBlock {
  const UiKitUnknownBlock(this.type, this.json, {super.blockId, super.appId});

  final String type;
  final Json json;

  @override
  String toString() => 'UiKitUnknownBlock($type)';
}

/// Bloki z `Message.blocks` (albo widoku). Wartości, które nie są obiektami, są pomijane.
///
/// Blok `conditional` zamienia się w swoje bloki `render`, gdy jego `when.engine` nie ma
/// albo zawiera [uiKitEngine], a inaczej znika (`resolveConditionalBlocks` z ui-kit, z
/// `engine: 'rocket.chat'` jak klient web).
List<UiKitBlock> parseUiKitBlocks(Object? json) {
  if (json is! List<Object?>) return const [];
  return List.unmodifiable([
    for (final item in json)
      if (item is Json) ..._resolved(item),
  ]);
}

List<UiKitBlock> _resolved(Json block) {
  if (block['type'] != 'conditional') return [UiKitBlock.fromJson(block)];
  final when = block['when'];
  final engines = when is Json ? when['engine'] : null;
  if (engines is List<Object?> && !engines.contains(uiKitEngine)) {
    return const [];
  }
  return parseUiKitBlocks(block['render']);
}

// --- Interakcje -------------------------------------------------------------------------

/// Akcja na elemencie bloku w wiadomości (`blockAction` z kontenerem `message`).
@immutable
final class UiKitBlockAction {
  const UiKitBlockAction({
    required this.appId,
    required this.actionId,
    required this.messageId,
    required this.roomId,
    this.blockId,
    this.value,
    this.threadId,
  });

  final String appId;
  final String actionId;
  final String? blockId;

  /// Wartość elementu: napis (przycisk, lista, data), lista napisów (wielokrotny wybór).
  final Object? value;
  final String messageId;
  final String roomId;
  final String? threadId;

  /// Ciało `POST /api/apps/ui.interaction/<appId>` z [triggerId].
  Json toJson(String triggerId) => {
    'type': 'blockAction',
    'actionId': actionId,
    'payload': {'blockId': blockId ?? '', 'value': value},
    'container': {'type': 'message', 'id': messageId},
    'mid': messageId,
    'rid': roomId,
    'tmid': ?threadId,
    'triggerId': triggerId,
  };

  @override
  bool operator ==(Object other) =>
      other is UiKitBlockAction &&
      other.appId == appId &&
      other.actionId == actionId &&
      other.blockId == blockId &&
      other.value == value &&
      other.messageId == messageId &&
      other.roomId == roomId &&
      other.threadId == threadId;

  @override
  int get hashCode =>
      Object.hash(appId, actionId, blockId, value, messageId, roomId, threadId);

  @override
  String toString() => 'UiKitBlockAction($appId, $actionId, $messageId)';
}

/// Rodzaj odpowiedzi aplikacji (`ServerInteraction.type`).
enum UiKitInteractionType {
  modalOpen('modal.open'),
  modalPush('modal.push'),
  modalUpdate('modal.update'),
  modalClose('modal.close'),
  modalClear('modal.clear'),
  bannerOpen('banner.open'),
  bannerUpdate('banner.update'),
  bannerClose('banner.close'),
  contextualBarOpen('contextual_bar.open'),
  contextualBarUpdate('contextual_bar.update'),
  contextualBarClose('contextual_bar.close'),
  errors('errors'),
  unknown('');

  const UiKitInteractionType(this.wire);

  final String wire;
}

/// Widok z odpowiedzi aplikacji: okno, pasek boczny albo baner (`ModalView`,
/// `ContextualBarView`, `BannerView` z ui-kit 9.1.2).
@immutable
final class UiKitView {
  const UiKitView({
    required this.id,
    required this.appId,
    required this.blocks,
    this.title,
    this.submit,
    this.close,
    this.showIcon = false,
    this.submitDisabled = false,
    this.clearOnClose = false,
    this.notifyOnClose = true,
    this.variant,
    this.json = const {},
  });

  factory UiKitView.fromJson(Json json, {String? appId}) {
    final view = json;
    final viewAppId = view['appId'] is String
        ? view['appId']! as String
        : appId ?? '';
    final submit = view['submit'];
    final close = view['close'];
    return UiKitView(
      id: (view['id'] ?? view['viewId'] ?? '').toString(),
      appId: viewAppId,
      title: UiKitText.fromJson(view['title']),
      blocks: parseUiKitBlocks(view['blocks']),
      submit: _button(submit, viewAppId),
      close: _button(close, viewAppId),
      showIcon: view['showIcon'] == true,
      submitDisabled: view['submit_disabled'] == true,
      clearOnClose: view['clearOnClose'] == true,
      notifyOnClose: view['notifyOnClose'] != false,
      variant: _string(view['variant']),
      json: view,
    );
  }

  final String id;
  final String appId;
  final UiKitText? title;
  final List<UiKitBlock> blocks;
  final UiKitButton? submit;
  final UiKitButton? close;

  /// Okno z ikoną aplikacji w nagłówku (`showIcon`).
  final bool showIcon;

  /// `submit_disabled`: przycisk wysłania nieaktywny.
  final bool submitDisabled;

  /// Zamknięcie zamyka wszystkie okna tej aplikacji (`clearOnClose`).
  final bool clearOnClose;

  /// Czy zamknięcie wysyła `viewClosed` do aplikacji (domyślnie tak).
  final bool notifyOnClose;

  /// Rodzaj banera: `neutral`, `info`, `success`, `warning`, `danger`.
  final String? variant;

  /// Surowy widok: wraca do aplikacji przy wysłaniu i zamknięciu.
  final Json json;

  /// Widok po aktualizacji: aplikacja może przysłać tylko zmienione pola, więc nowe pola
  /// nakładają się na dotychczasowe (jak `{...view, ...update}` w kliencie web).
  UiKitView merged(Json update) =>
      UiKitView.fromJson({...json, ...update}, appId: appId);
}

/// Odpowiedź aplikacji na interakcję: w odpowiedzi REST albo strumieniem
/// `<uid>/uiInteraction`. Klient obsługuje ją tylko, gdy zna [triggerId].
@immutable
final class UiKitServerInteraction {
  const UiKitServerInteraction({
    required this.type,
    required this.triggerId,
    required this.appId,
    this.view,
    this.viewId,
    this.errors = const {},
    this.json = const {},
  });

  /// Null, gdy JSON nie wygląda na odpowiedź UiKit (brak `type` albo `triggerId`).
  static UiKitServerInteraction? fromJson(Object? json) {
    if (json is! Json ||
        json['type'] is! String ||
        json['triggerId'] is! String) {
      return null;
    }
    final type = UiKitInteractionType.values.firstWhere(
      (t) => t.wire == json['type'],
      orElse: () => UiKitInteractionType.unknown,
    );
    final appId = json['appId'] is String ? json['appId']! as String : '';
    final rawView = json['view'];
    // `banner.open` niesie pola widoku bezpośrednio w odpowiedzi.
    final view = rawView is Json
        ? UiKitView.fromJson(rawView, appId: appId)
        : type == UiKitInteractionType.bannerOpen
        ? UiKitView.fromJson({
            for (final MapEntry(:key, :value) in json.entries)
              if (key != 'type' && key != 'triggerId') key: value,
          }, appId: appId)
        : null;
    // ui-kit opisuje błędy jako listę obiektów, renderer web przyjmuje też jeden obiekt.
    final rawErrors = json['errors'];
    final errors = <String, String>{
      for (final entry in [
        if (rawErrors is List<Object?>) ...rawErrors else rawErrors,
      ])
        if (entry is Json)
          for (final MapEntry(:key, :value) in entry.entries)
            if (value is String) key: value,
    };
    return UiKitServerInteraction(
      type: type,
      triggerId: json['triggerId']! as String,
      appId: appId,
      view: view,
      viewId: json['viewId'] is String ? json['viewId']! as String : view?.id,
      errors: errors,
      json: json,
    );
  }

  final UiKitInteractionType type;
  final String triggerId;
  final String appId;
  final UiKitView? view;
  final String? viewId;

  /// Dla [UiKitInteractionType.errors]: błąd pola (`actionId`) w widoku [viewId].
  final Map<String, String> errors;
  final Json json;

  @override
  String toString() => 'UiKitServerInteraction(${type.wire}, $triggerId)';
}

// --- Odczyt -----------------------------------------------------------------------------

UiKitButton? _button(Object? json, String appId) => switch (json) {
  final Json button => switch (UiKitElement.fromJson(button, appId: appId)) {
    final UiKitButton parsed => parsed,
    _ => null,
  },
  _ => null,
};

String? _string(Object? value) => value is String ? value : null;

int? _int(Object? value) => value is num ? value.toInt() : null;

List<UiKitOption> _options(Object? json) => List.unmodifiable([
  if (json is List<Object?>)
    for (final item in json) ?UiKitOption.fromJson(item),
]);

List<UiKitOptionGroup> _groups(Object? json) => List.unmodifiable([
  if (json is List<Object?>)
    for (final item in json)
      if (item is Json)
        if (UiKitText.fromJson(item['label']) case final label?)
          UiKitOptionGroup(label: label, options: _options(item['options'])),
]);

List<String> _values(Object? values, Object? options) {
  if (values is String) return [values];
  if (values is List<Object?>) {
    return List.unmodifiable(values.whereType<String>());
  }
  if (options is Json) {
    final option = UiKitOption.fromJson(options);
    return option == null ? const [] : [option.value];
  }
  if (options is List<Object?>) {
    return List.unmodifiable(_options(options).map((o) => o.value));
  }
  return const [];
}

UiKitElement _element(Json json, String? parentAppId, String? parentBlockId) {
  final type = _string(json['type']) ?? '';
  final appId = _string(json['appId']) ?? parentAppId;
  final blockId = _string(json['blockId']) ?? parentBlockId;
  final actionId = _string(json['actionId']);
  final confirm = UiKitConfirmation.fromJson(json['confirm']);
  final placeholder = UiKitText.fromJson(json['placeholder']);
  final dispatch = List<String>.unmodifiable([
    if (json['dispatchActionConfig'] case final List<Object?> list)
      ...list.whereType<String>(),
  ]);
  switch (type) {
    case 'plain_text' || 'mrkdwn':
      return UiKitTextElement(UiKitText.fromJson(json)!);
    case 'button':
      return UiKitButton(
        text: UiKitText.fromJson(json['text']) ?? const UiKitPlainText(''),
        url: uiKitSafeUrl(json['url']),
        value: _string(json['value']),
        style: UiKitButtonStyle.values.firstWhere(
          (s) => s.name == json['style'],
          orElse: () => json['secondary'] == true
              ? UiKitButtonStyle.secondary
              : UiKitButtonStyle.normal,
        ),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'static_select' || 'multi_static_select':
      final multiple = type == 'multi_static_select';
      return UiKitSelect(
        multiple: multiple,
        placeholder: placeholder,
        options: _options(json['options']),
        optionGroups: _groups(json['optionGroups']),
        initialValues: _values(json['initialValue'], json['initialOption']),
        maxSelectItems: _int(json['maxSelectItems']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'overflow':
      return UiKitOverflow(
        options: _options(json['options']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'time_picker' || 'timepicker':
      return UiKitTimePicker(
        placeholder: placeholder,
        initialTime: _string(json['initialTime']),
        timezone: _string(json['timezone']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'linear_scale':
      return UiKitLinearScale(
        minValue: _int(json['minValue']) ?? 0,
        maxValue: _int(json['maxValue']) ?? 10,
        initialValue: _int(json['initialValue']),
        preLabel: UiKitText.fromJson(json['preLabel']),
        postLabel: UiKitText.fromJson(json['postLabel']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'datepicker':
      return UiKitDatePicker(
        placeholder: placeholder,
        initialDate: _string(json['initialDate']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'plain_text_input' ||
        'number_input' ||
        'email_text_input' ||
        'url_text_input':
      return UiKitTextInput(
        kind: switch (type) {
          'number_input' => UiKitTextInputKind.number,
          'email_text_input' => UiKitTextInputKind.email,
          'url_text_input' => UiKitTextInputKind.url,
          _ => UiKitTextInputKind.plain,
        },
        placeholder: placeholder,
        initialValue:
            _string(json['initialValue']) ?? _string(json['initial_value']),
        multiline: json['multiline'] == true,
        minLength: _int(json['minLength']),
        maxLength: _int(json['maxLength']),
        decimalAllowed: json['is_decimal_allowed'] == true,
        minValue: _string(json['min_value']),
        maxValue: _string(json['max_value']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'toggle_switch' ||
        'checkbox' ||
        'checkboxes' ||
        'radio_button' ||
        'radio_buttons':
      final kind = switch (type) {
        'toggle_switch' => UiKitToggleKind.toggleSwitch,
        'radio_button' || 'radio_buttons' => UiKitToggleKind.radio,
        _ => UiKitToggleKind.checkbox,
      };
      return UiKitToggle(
        kind: kind,
        options: _options(json['options']),
        initialValues: kind == UiKitToggleKind.radio
            ? _values(null, json['initialOption'])
            : _values(null, json['initialOptions']),
        appId: appId,
        blockId: blockId,
        actionId: actionId,
        confirm: confirm,
        dispatchActionConfig: dispatch,
      );
    case 'image':
      final url = uiKitSafeUrl(json['imageUrl']);
      if (url == null) return UiKitUnknownElement(type, json);
      return UiKitImageElement(
        imageUrl: url,
        altText: _string(json['altText']) ?? '',
      );
  }
  return UiKitUnknownElement(type, json, appId: appId, blockId: blockId);
}

UiKitPreviewImage? _previewImage(Object? json) {
  if (json is! Json) return null;
  final url = uiKitSafeUrl(json['url']);
  if (url == null) return null;
  final dimensions = json['dimensions'];
  return (
    url: url,
    width: dimensions is Json ? _int(dimensions['width']) : null,
    height: dimensions is Json ? _int(dimensions['height']) : null,
  );
}

List<UiKitText> _texts(Object? json) => List.unmodifiable([
  if (json is List<Object?>)
    for (final item in json) ?UiKitText.fromJson(item)
  else
    ?UiKitText.fromJson(json),
]);

List<UiKitElement> _elements(Object? json, String? appId, String? blockId) =>
    List.unmodifiable([
      if (json is List<Object?>)
        for (final item in json)
          UiKitElement.fromJson(item, appId: appId, blockId: blockId),
    ]);

UiKitBlock _block(Json json) {
  final type = _string(json['type']) ?? '';
  final blockId = _string(json['blockId']);
  final appId = _string(json['appId']);
  switch (type) {
    case 'section':
      final accessory = json['accessory'];
      return UiKitSection(
        text: UiKitText.fromJson(json['text']),
        fields: _texts(json['fields']),
        accessory: accessory is Json
            ? UiKitElement.fromJson(accessory, appId: appId, blockId: blockId)
            : null,
        blockId: blockId,
        appId: appId,
      );
    case 'divider':
      return UiKitDivider(blockId: blockId, appId: appId);
    case 'context':
      return UiKitContext(
        elements: _elements(json['elements'], appId, blockId),
        blockId: blockId,
        appId: appId,
      );
    case 'actions':
      return UiKitActions(
        elements: _elements(json['elements'], appId, blockId),
        blockId: blockId,
        appId: appId,
      );
    case 'image':
      final url = uiKitSafeUrl(json['imageUrl']);
      if (url == null) break;
      return UiKitImageBlock(
        imageUrl: url,
        altText: _string(json['altText']) ?? '',
        title: UiKitText.fromJson(json['title']),
        blockId: blockId,
        appId: appId,
      );
    case 'input':
      final label = UiKitText.fromJson(json['label']);
      if (label == null || json['element'] is! Json) break;
      return UiKitInput(
        label: label,
        element: UiKitElement.fromJson(
          json['element'],
          appId: appId,
          blockId: blockId,
        ),
        hint: UiKitText.fromJson(json['hint']),
        optional: json['optional'] == true,
        blockId: blockId,
        appId: appId,
      );
    case 'preview':
      final footer = json['footer'];
      final parsedFooter = footer is Json ? UiKitBlock.fromJson(footer) : null;
      return UiKitPreview(
        title: _texts(json['title']),
        description: _texts(json['description']),
        thumb: _previewImage(json['thumb']),
        image: _previewImage(json['preview']),
        externalUrl: uiKitSafeUrl(json['externalUrl']),
        footer: parsedFooter is UiKitContext ? parsedFooter : null,
        blockId: blockId,
        appId: appId,
      );
    case 'callout':
      final text = UiKitText.fromJson(json['text']);
      if (text == null) break;
      final accessory = json['accessory'];
      return UiKitCallout(
        title: UiKitText.fromJson(json['title']),
        text: text,
        variant: UiKitCalloutVariant.values.firstWhere(
          (v) => v.name == json['variant'],
          orElse: () => UiKitCalloutVariant.neutral,
        ),
        accessory: accessory is Json
            ? UiKitElement.fromJson(accessory, appId: appId, blockId: blockId)
            : null,
        blockId: blockId,
        appId: appId,
      );
    case 'video_conf':
      final callId = _string(json['callId']);
      if (callId == null) break;
      return UiKitVideoConference(
        callId: callId,
        blockId: blockId,
        appId: appId,
      );
  }
  return UiKitUnknownBlock(type, json, blockId: blockId, appId: appId);
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameMap(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final MapEntry(:key, :value) in a.entries) {
    if (b[key] != value) return false;
  }
  return true;
}

// --- Stare akcje załączników (`attachments[].actions`) -----------------------------------

/// Co robi przycisk starej akcji bez adresu (`msg_processing_type`).
enum AttachmentActionProcessing {
  /// Wysyła [AttachmentAction.message] jako wiadomość (domyślne).
  sendMessage,

  /// Wstawia [AttachmentAction.message] do pola pisania.
  respondWithMessage,

  /// Cytuje wiadomość [AttachmentAction.messageId] w polu pisania.
  respondWithQuotedMessage,
}

/// Przycisk z `attachments[].actions` (`MessageAttachmentAction` w core-typings 9.1.2).
@immutable
final class AttachmentAction {
  const AttachmentAction({
    this.text = '',
    this.imageUrl,
    this.url,
    this.isWebview = false,
    this.message,
    this.processing = AttachmentActionProcessing.sendMessage,
    this.messageId,
  });

  /// Napis przycisku (gdy brak [imageUrl]).
  final String text;

  /// Obrazek zamiast napisu (tylko http i https).
  final Uri? imageUrl;

  /// Adres do otwarcia (tylko http i https); z nim przycisk niczego nie wysyła.
  final Uri? url;

  /// Wskazówka, żeby otworzyć adres w oknie w aplikacji.
  final bool isWebview;

  /// Treść `msg` dla [processing].
  final String? message;
  final AttachmentActionProcessing processing;

  /// `msgId` dla [AttachmentActionProcessing.respondWithQuotedMessage].
  final String? messageId;

  @override
  bool operator ==(Object other) =>
      other is AttachmentAction &&
      other.text == text &&
      other.imageUrl == imageUrl &&
      other.url == url &&
      other.isWebview == isWebview &&
      other.message == message &&
      other.processing == processing &&
      other.messageId == messageId;

  @override
  int get hashCode => Object.hash(
    text,
    imageUrl,
    url,
    isWebview,
    message,
    processing,
    messageId,
  );

  @override
  String toString() => 'AttachmentAction($text, $url, ${processing.name})';
}

/// Przyciski do pokazania z surowego `Attachment.actions`, z tym samym filtrem co web:
/// tylko `type: button` z napisem albo obrazkiem i z adresem albo `msg_in_chat_window`.
/// Adres spoza http(s) dyskwalifikuje przycisk z adresem.
List<AttachmentAction> parseAttachmentActions(Object? actions) {
  if (actions is! List<Object?>) return const [];
  final result = <AttachmentAction>[];
  for (final item in actions) {
    if (item is! Json || item['type'] != 'button') continue;
    final text = _string(item['text']) ?? '';
    final image = uiKitSafeUrl(item['image_url']);
    if (text.isEmpty && image == null) continue;
    final rawUrl = _string(item['url']);
    final url = uiKitSafeUrl(rawUrl);
    if (rawUrl != null && rawUrl.isNotEmpty && url == null) continue;
    if (url == null && item['msg_in_chat_window'] != true) continue;
    result.add(
      AttachmentAction(
        text: text,
        imageUrl: image,
        url: url,
        isWebview: item['is_webview'] == true,
        message: _string(item['msg']),
        processing: AttachmentActionProcessing.values.firstWhere(
          (p) => p.name == item['msg_processing_type'],
          orElse: () => AttachmentActionProcessing.sendMessage,
        ),
        messageId: _string(item['msgId']),
      ),
    );
  }
  return List.unmodifiable(result);
}
