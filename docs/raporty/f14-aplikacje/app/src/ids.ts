// Identyfikatory scenariuszy f14 — lustro emulatora; zmieniać tylko razem z nim.

export const VIEW_FORM = 'f14-form';
export const VIEW_SECOND = 'f14-second';
export const VIEW_BAR = 'f14-bar';
export const VIEW_BANNER = 'f14-banner';

export const A = {
    OPEN_MODAL: 'open_modal',
    SLOW: 'slow',
    VERY_SLOW: 'very_slow',
    FAIL: 'fail',
    NOOP: 'noop',
    UPDATE: 'update',
    PUSH: 'push',
    CLOSE: 'close',
    CLEAR: 'clear',
    BAR_OPEN: 'bar_open',
    BAR_UPDATE: 'bar_update',
    BAR_CLOSE: 'bar_close',
    BANNER_OPEN: 'banner_open',
    BANNER_CLOSE: 'banner_close',
} as const;

// Elementy wyboru i pozostałe — każdy actionId spoza `A` kończy się wiadomością „f14 wartość: <JSON>”.
export const SEL = {
    STATIC: 'static_select',
    MULTI: 'multi_static_select',
    OVERFLOW: 'overflow',
    DATE: 'datepicker',
    DATETIME: 'datetimepicker',
    TIME: 'time_picker',
    TOGGLE: 'toggle_switch',
    CHECKBOX: 'checkbox',
    RADIO: 'radio_button',
    SCALE: 'linear_scale',
    USERS: 'users_select',
    CHANNELS: 'channels_select',
    CONVERSATIONS: 'conversations_select',
    EXTERNAL: 'external_select',
    URL: 'url',
    VALUE: 'value',
    CONFIRM: 'confirm',
    TAB_1: 'tab_1',
    TAB_2: 'tab_2',
    FEEDBACK: 'feedback',
    ICON_BUTTON: 'icon_button',
    MSG_INPUT: 'msg_input',
} as const;

// Pola formularza f14-form: blockId == actionId == nazwa pola.
export const F = {
    NAME: 'name',
    BIO: 'bio',
    CHOICE: 'choice',
    CHOICES: 'choices',
    DATE: 'date',
    SCALE: 'scale',
    CHECK: 'check',
    RADIO: 'radio',
    TOGGLE: 'toggle',
    TIME: 'time',
} as const;

// Adresy serwera pomocniczego (obrazki, linki, „rozmowa”).
export const HELPER = 'http://127.0.0.1:3299';
export const IMG = `${HELPER}/f14.png`;
