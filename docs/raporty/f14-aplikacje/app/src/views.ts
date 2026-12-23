import type { IUIKitSurfaceViewParam } from '@rocket.chat/apps-engine/definition/accessors';
import type { LayoutBlock } from '@rocket.chat/ui-kit';
import { A, F, IMG, HELPER, SEL, VIEW_BANNER, VIEW_BAR, VIEW_FORM, VIEW_SECOND } from './ids';

// Bloki piszemy jako zwykłe obiekty JSON; `fill` dopisuje appId i blockId (wymagane przez
// ui-kit w każdym bloku i elemencie z actionId), a potem rzutujemy na typy ui-kit.
type Obj = { [k: string]: unknown };

function walk(appId: string, node: unknown, blockId?: string): unknown {
    if (Array.isArray(node)) {
        return node.map((n) => walk(appId, n, blockId));
    }
    if (node && typeof node === 'object') {
        const o: Obj = { ...(node as Obj) };
        const own = typeof o.blockId === 'string' ? o.blockId : blockId;
        if (typeof o.blockId === 'string' || typeof o.actionId === 'string') {
            o.appId = appId;
        }
        if (typeof o.actionId === 'string' && !o.blockId && own) {
            o.blockId = own;
        }
        for (const k of Object.keys(o)) {
            if (k !== 'appId' && k !== 'blockId') {
                o[k] = walk(appId, o[k], own);
            }
        }
        return o;
    }
    return node;
}

export function fill(appId: string, blocks: Obj[]): LayoutBlock[] {
    return walk(appId, blocks) as LayoutBlock[];
}

function fillOne<T>(appId: string, el: Obj, blockId: string): T {
    return walk(appId, el, blockId) as T;
}

// --- pomocnicze -----------------------------------------------------------------------------

export interface IMeta {
    rid?: string;
    tmid?: string;
    mid?: string;
}

export function parseMeta(raw?: string): IMeta {
    if (!raw) {
        return {};
    }
    try {
        const m = JSON.parse(raw);
        return m && typeof m === 'object' ? (m as IMeta) : {};
    } catch {
        return {};
    }
}

const pt = (text: string) => ({ type: 'plain_text' as const, text, emoji: true });
const md = (text: string) => ({ type: 'mrkdwn' as const, text });
const opt = (value: string, label: string) => ({ text: pt(label), value });
const OPTS = [opt('a', 'Opcja A'), opt('b', 'Opcja B'), opt('c', 'Opcja C')];
const btn = (actionId: string, label: string, extra: Obj = {}) => ({ type: 'button', actionId, text: pt(label), ...extra });
const now = () => new Date().toISOString().substr(11, 8);
const today = () => new Date().toISOString().substr(0, 10);

// --- okno f14-form ---------------------------------------------------------------------------

export type ViewParam = IUIKitSurfaceViewParam & { id: string };

export function formView(appId: string, meta: IMeta, o: { updated?: boolean } = {}): Omit<ViewParam, 'type'> {
    const blocks: Obj[] = [
        o.updated
            ? { type: 'section', blockId: 'form_intro', text: md(`*Zaktualizowano* (modal.update) o ${now()}`) }
            : { type: 'section', blockId: 'form_intro', text: md('Formularz *f14*. Pole `name` jest wymagane; `slow` = 4 s, `fail` = błąd.') },
    ];
    if (meta.mid) {
        blocks.push({ type: 'section', blockId: 'form_message', text: md(`Wiadomość: \`${meta.mid}\``) });
    }
    blocks.push(
        {
            type: 'input', blockId: F.NAME, label: pt('Imię (name)'), optional: false,
            element: { type: 'plain_text_input', actionId: F.NAME, placeholder: pt('wpisz imię') },
        },
        {
            type: 'input', blockId: F.BIO, label: pt('O sobie (bio)'), optional: true,
            element: { type: 'plain_text_input', actionId: F.BIO, multiline: true, placeholder: pt('kilka zdań') },
        },
        {
            type: 'input', blockId: F.CHOICE, label: pt('Wybór (static_select)'), optional: true,
            element: { type: 'static_select', actionId: F.CHOICE, placeholder: pt('wybierz'), options: OPTS },
        },
        {
            type: 'input', blockId: F.CHOICES, label: pt('Wiele (multi_static_select)'), optional: true,
            element: { type: 'multi_static_select', actionId: F.CHOICES, placeholder: pt('wybierz kilka'), options: OPTS },
        },
        {
            type: 'input', blockId: F.DATE, label: pt('Data (datepicker)'), optional: true,
            element: { type: 'datepicker', actionId: F.DATE, initialDate: today() },
        },
        {
            type: 'input', blockId: F.SCALE, label: pt('Ocena (linear_scale)'), optional: true,
            element: { type: 'linear_scale', actionId: F.SCALE, minValue: 1, maxValue: 5, preLabel: pt('słabo'), postLabel: pt('super') },
        },
        {
            type: 'input', blockId: F.CHECK, label: pt('Zaznacz (checkbox)'), optional: true,
            element: { type: 'checkbox', actionId: F.CHECK, options: OPTS },
        },
        {
            type: 'input', blockId: F.RADIO, label: pt('Jedno (radio_button)'), optional: true,
            element: { type: 'radio_button', actionId: F.RADIO, options: OPTS },
        },
        {
            type: 'input', blockId: F.TOGGLE, label: pt('Przełącznik (toggle_switch)'), optional: true,
            element: { type: 'toggle_switch', actionId: F.TOGGLE, options: [opt('on', 'Włączone')] },
        },
        {
            type: 'input', blockId: F.TIME, label: pt('Godzina (time_picker)'), optional: true,
            element: { type: 'time_picker', actionId: F.TIME, initialTime: '12:00' },
        },
        { type: 'divider', blockId: 'form_div' },
        {
            type: 'actions', blockId: 'form_actions',
            elements: [
                btn(A.UPDATE, 'Aktualizuj (update)'),
                btn(A.PUSH, 'Drugie okno (push)', { style: 'primary' }),
                btn(A.CLOSE, 'Zamknij (close)'),
                btn(A.CLEAR, 'Zamknij wszystkie (clear)', { style: 'danger' }),
                btn(A.NOOP, 'Nic (noop)'),
            ],
        },
        {
            type: 'actions', blockId: 'form_actions2',
            elements: [btn(A.SLOW, 'Wolno 4 s (slow)'), btn(A.FAIL, 'Błąd (fail)', { style: 'danger' }), btn(A.BAR_OPEN, 'Panel (bar_open)')],
        },
    );
    return {
        id: VIEW_FORM,
        title: pt(o.updated ? 'f14 — zaktualizowano' : 'f14 — formularz'),
        blocks: fill(appId, blocks),
        submit: fillOne(appId, btn('submit', 'Wyślij', { style: 'primary' }), 'form_submit'),
        close: fillOne(appId, btn('cancel', 'Anuluj'), 'form_close'),
        private_metadata: JSON.stringify(meta),
        notifyOnClose: true,
    };
}

export function secondView(appId: string, meta: IMeta, o: { updated?: boolean } = {}): Omit<ViewParam, 'type'> {
    const blocks: Obj[] = [
        {
            type: 'section', blockId: 'second_intro',
            text: md(o.updated ? `*Zaktualizowano* drugie okno o ${now()}` : 'Drugie okno na stosie (modal.push). Pod spodem leży `f14-form`.'),
        },
        {
            type: 'actions', blockId: 'second_actions',
            elements: [
                btn(A.CLOSE, 'Zamknij to (close)'),
                btn(A.CLEAR, 'Zamknij wszystkie (clear)', { style: 'danger' }),
                btn(A.UPDATE, 'Aktualizuj (update)'),
                btn(A.PUSH, 'Jeszcze jedno (push)'),
                btn(A.NOOP, 'Nic (noop)'),
            ],
        },
    ];
    return {
        id: VIEW_SECOND,
        title: pt(o.updated ? 'f14 — drugie (zaktualizowano)' : 'f14 — drugie okno'),
        blocks: fill(appId, blocks),
        submit: fillOne(appId, btn('submit', 'OK', { style: 'primary' }), 'second_submit'),
        close: fillOne(appId, btn('cancel', 'Wróć'), 'second_close'),
        private_metadata: JSON.stringify(meta),
        notifyOnClose: true,
    };
}

// --- panel f14-bar ---------------------------------------------------------------------------

export function barView(appId: string, meta: IMeta, o: { updated?: boolean } = {}): Omit<ViewParam, 'type'> {
    const blocks: Obj[] = [
        {
            type: 'tab_navigation', blockId: 'bar_tabs',
            tabs: [
                { type: 'tab', actionId: SEL.TAB_1, title: pt('Zakładka 1'), selected: true },
                { type: 'tab', actionId: SEL.TAB_2, title: pt('Zakładka 2') },
            ],
        },
        {
            type: 'section', blockId: 'bar_intro',
            text: md(o.updated ? `*Panel zaktualizowany* (contextual_bar.update) o ${now()}` : 'Panel boczny *f14* (contextual_bar.open).'),
        },
        { type: 'section', blockId: 'bar_fields', fields: [md('*Pole 1*\nwartość'), pt('Pole 2: tekst zwykły')] },
        { type: 'divider', blockId: 'bar_div' },
        {
            type: 'actions', blockId: 'bar_actions',
            elements: [
                btn(A.BAR_UPDATE, 'Aktualizuj (bar_update)', { style: 'primary' }),
                btn(A.BAR_CLOSE, 'Zamknij (bar_close)', { style: 'danger' }),
                btn(A.OPEN_MODAL, 'Okno (open_modal)'),
                btn(A.NOOP, 'Nic (noop)'),
            ],
        },
        {
            type: 'actions', blockId: 'bar_selects',
            elements: [
                { type: 'static_select', actionId: SEL.STATIC, placeholder: pt('static_select'), options: OPTS },
                { type: 'datepicker', actionId: SEL.DATE, placeholder: pt('datepicker') },
            ],
        },
        { type: 'context', blockId: 'bar_ctx', elements: [md(`f14 · ${now()}`)] },
    ];
    return {
        id: VIEW_BAR,
        title: pt(o.updated ? 'f14 — panel (zaktualizowano)' : 'f14 — panel'),
        blocks: fill(appId, blocks),
        close: fillOne(appId, btn('bar_x', 'Zamknij'), 'bar_close_btn'),
        private_metadata: JSON.stringify(meta),
        notifyOnClose: true,
    };
}

// --- baner f14-banner (poza API 1.69 — patrz README) ------------------------------------------

export function bannerFields(appId: string): Obj {
    return {
        viewId: VIEW_BANNER,
        variant: 'info',
        inline: false,
        title: 'f14 — baner',
        blocks: fill(appId, [
            { type: 'section', blockId: 'banner_intro', text: md('Baner *f14* (banner.open).') },
            {
                type: 'actions', blockId: 'banner_actions',
                elements: [btn(A.BANNER_CLOSE, 'Zamknij (banner_close)', { style: 'danger' }), btn(A.OPEN_MODAL, 'Okno (open_modal)'), btn(A.NOOP, 'Nic (noop)')],
            },
        ]),
    };
}

// --- wiadomości ------------------------------------------------------------------------------

/** Część 1 scenariusza `bloki`: bloki wymienione w specyfikacji. */
export function blocksCore(appId: string): LayoutBlock[] {
    return fill(appId, [
        { type: 'section', blockId: 'sec_mrkdwn', text: md('*section* z tekstem `mrkdwn` i _kursywą_; accessory: button'), accessory: btn(A.NOOP, 'noop') },
        {
            type: 'section', blockId: 'sec_plain', text: pt('section z plain_text, fields i accessory: image'),
            fields: [md('*Pole mrkdwn*\nwartość 1'), pt('Pole plain_text: wartość 2'), md('*Trzecie*\n`kod`'), pt('Czwarte')],
            accessory: { type: 'image', imageUrl: IMG, altText: 'obrazek f14' },
        },
        {
            type: 'section', blockId: 'sec_overflow', text: md('accessory: *overflow*'),
            accessory: { type: 'overflow', actionId: SEL.OVERFLOW, options: [opt('o1', 'Pierwsza'), opt('o2', 'Druga'), opt('o3', 'Trzecia')] },
        },
        { type: 'section', blockId: 'sec_date', text: md('accessory: *datepicker*'), accessory: { type: 'datepicker', actionId: SEL.DATE, initialDate: today() } },
        {
            type: 'section', blockId: 'sec_static', text: md('accessory: *static_select*'),
            accessory: { type: 'static_select', actionId: SEL.STATIC, placeholder: pt('wybierz'), options: OPTS },
        },
        {
            type: 'section', blockId: 'sec_multi', text: md('accessory: *multi_static_select*'),
            accessory: { type: 'multi_static_select', actionId: SEL.MULTI, placeholder: pt('wybierz kilka'), options: OPTS },
        },
        { type: 'section', blockId: 'sec_checkbox', text: md('accessory: *checkbox*'), accessory: { type: 'checkbox', actionId: SEL.CHECKBOX, options: OPTS.slice(0, 2) } },
        { type: 'section', blockId: 'sec_radio', text: md('accessory: *radio_button*'), accessory: { type: 'radio_button', actionId: SEL.RADIO, options: OPTS.slice(0, 2) } },
        { type: 'section', blockId: 'sec_time', text: md('accessory: *time_picker*'), accessory: { type: 'time_picker', actionId: SEL.TIME, initialTime: '09:30' } },
        { type: 'section', blockId: 'sec_users', text: md('accessory: *users_select*'), accessory: { type: 'users_select', actionId: SEL.USERS, placeholder: pt('użytkownik') } },
        { type: 'section', blockId: 'sec_channels', text: md('accessory: *channels_select*'), accessory: { type: 'channels_select', actionId: SEL.CHANNELS, placeholder: pt('kanał') } },
        {
            type: 'section', blockId: 'sec_conversations', text: md('accessory: *conversations_select*'),
            accessory: { type: 'conversations_select', actionId: SEL.CONVERSATIONS, placeholder: pt('rozmowa') },
        },
        {
            type: 'section', blockId: 'sec_external', text: md('accessory: *external_select* (opcje z executeBlockSuggestionHandler)'),
            accessory: { type: 'external_select', actionId: SEL.EXTERNAL, placeholder: pt('szukaj'), min_query_length: 0 },
        },
        { type: 'divider', blockId: 'div_1' },
        { type: 'image', blockId: 'img_1', imageUrl: IMG, altText: 'obrazek f14', title: pt('image z tytułem') },
        { type: 'context', blockId: 'ctx_1', elements: [md('context: *mrkdwn*'), pt('plain_text'), { type: 'image', imageUrl: IMG, altText: 'ikonka' }] },
        {
            type: 'actions', blockId: 'act_buttons',
            elements: [
                btn(A.NOOP, 'Zwykły (noop)'),
                btn(A.OPEN_MODAL, 'Okno (open_modal)', { style: 'primary' }),
                btn(A.FAIL, 'Błąd (fail)', { style: 'danger' }),
                btn(SEL.URL, 'Link (url)', { url: `${HELPER}/f14-link` }),
                btn(SEL.VALUE, 'Z wartością (value)', { value: 'f14-value' }),
            ],
        },
        {
            type: 'actions', blockId: 'act_buttons2',
            elements: [
                btn(A.SLOW, 'Wolno 4 s (slow)'),
                btn(A.VERY_SLOW, 'Bardzo wolno 8 s (very_slow)'),
                btn(A.BAR_OPEN, 'Panel (bar_open)'),
                btn(A.BANNER_OPEN, 'Baner (banner_open)'),
                btn(SEL.CONFIRM, 'Z potwierdzeniem (confirm)', {
                    value: 'confirmed',
                    confirm: { title: pt('Na pewno?'), text: md('Okno potwierdzenia *confirm*'), confirm: pt('Tak'), deny: pt('Nie'), style: 'primary' },
                }),
            ],
        },
        {
            type: 'actions', blockId: 'act_selects',
            elements: [
                { type: 'static_select', actionId: SEL.STATIC, placeholder: pt('static_select'), options: OPTS },
                { type: 'multi_static_select', actionId: SEL.MULTI, placeholder: pt('multi_static_select'), options: OPTS },
                { type: 'overflow', actionId: SEL.OVERFLOW, options: [opt('o1', 'Pierwsza'), opt('o2', 'Druga')] },
                { type: 'datepicker', actionId: SEL.DATE, placeholder: pt('datepicker') },
                { type: 'time_picker', actionId: SEL.TIME, placeholder: pt('time_picker') },
            ],
        },
        {
            type: 'actions', blockId: 'act_toggles',
            elements: [
                { type: 'toggle_switch', actionId: SEL.TOGGLE, options: [opt('on', 'toggle_switch')] },
                { type: 'checkbox', actionId: SEL.CHECKBOX, options: OPTS.slice(0, 2) },
                { type: 'radio_button', actionId: SEL.RADIO, options: OPTS.slice(0, 2) },
                { type: 'linear_scale', actionId: SEL.SCALE, minValue: 1, maxValue: 5 },
                { type: 'datetimepicker', actionId: SEL.DATETIME },
            ],
        },
        {
            type: 'preview', blockId: 'preview_1',
            title: [pt('preview: tytuł')],
            description: [md('preview: *opis* z miniaturą')],
            thumb: { url: IMG },
            footer: { type: 'context', blockId: 'preview_footer', elements: [md('stopka preview')] },
        },
        {
            type: 'callout', blockId: 'callout_1', variant: 'info', title: pt('callout'), text: md('Blok *callout* z accessory'),
            accessory: btn(A.OPEN_MODAL, 'Okno'),
        },
        { type: 'callout', blockId: 'callout_2', variant: 'danger', text: md('callout *danger* bez tytułu') },
    ]);
}

/** Część 2 scenariusza `bloki`: pozostałe bloki ui-kit 3.0.0 dozwolone w wiadomości. */
export function blocksExtended(appId: string): LayoutBlock[] {
    const rt = (text: string) => ({ type: 'rich_text', elements: [{ type: 'rich_text_section', elements: [{ type: 'text', text }] }] });
    return fill(appId, [
        { type: 'header', blockId: 'hdr_1', text: pt('header — bloki rozszerzone') },
        { type: 'markdown', blockId: 'md_1', text: '**markdown** z `kodem` i [linkiem](http://127.0.0.1:3299/f14-link)' },
        {
            type: 'rich_text', blockId: 'rt_1',
            elements: [
                { type: 'rich_text_section', elements: [{ type: 'text', text: 'rich_text: ' }, { type: 'text', text: 'pogrubione', style: { bold: true } }, { type: 'emoji', name: 'smile' }] },
                { type: 'rich_text_list', style: 'bullet', elements: [{ type: 'rich_text_section', elements: [{ type: 'text', text: 'punkt 1' }] }, { type: 'rich_text_section', elements: [{ type: 'text', text: 'punkt 2' }] }] },
                { type: 'rich_text_quote', elements: [{ type: 'text', text: 'cytat' }] },
                { type: 'rich_text_preformatted', elements: [{ type: 'text', text: 'kod blokowy' }] },
            ],
        },
        { type: 'alert', blockId: 'alert_1', level: 'warning', text: md('alert *warning*') },
        {
            type: 'actions', blockId: 'act_styles',
            elements: [
                btn('style_secondary', 'secondary', { style: 'secondary' }),
                btn('style_warning', 'warning', { style: 'warning' }),
                btn('style_success', 'success', { style: 'success' }),
            ],
        },
        {
            type: 'card', blockId: 'card_1', title: pt('card'), subtitle: pt('podtytuł'), body: md('treść *card*'), subtext: pt('subtext'),
            icon: { type: 'image', image_url: IMG, alt_text: 'ikona' },
            actions: [btn(A.OPEN_MODAL, 'Okno'), btn(A.NOOP, 'noop')],
        },
        {
            type: 'carousel', blockId: 'carousel_1',
            elements: [
                { type: 'card', blockId: 'carousel_c1', title: pt('karta 1'), body: md('pierwsza'), actions: [btn(A.NOOP, 'noop')] },
                { type: 'card', blockId: 'carousel_c2', title: pt('karta 2'), body: md('druga'), actions: [btn(A.OPEN_MODAL, 'Okno')] },
            ],
        },
        {
            type: 'container', blockId: 'container_1', title: pt('container'), subtitle: md('zwijany'), is_collapsible: true,
            child_blocks: [
                { type: 'section', blockId: 'container_sec', text: md('sekcja w kontenerze') },
                { type: 'actions', blockId: 'container_act', elements: [btn(A.NOOP, 'noop')] },
            ],
        },
        {
            type: 'context_actions', blockId: 'ctxact_1',
            elements: [
                { type: 'feedback_buttons', actionId: SEL.FEEDBACK, positive_button: { text: pt('👍'), value: 'good' }, negative_button: { text: pt('👎'), value: 'bad' } },
                { type: 'icon_button', actionId: SEL.ICON_BUTTON, icon: { type: 'icon', icon: 'star', variant: 'default' }, label: 'gwiazdka', value: 'star' },
            ],
        },
        {
            type: 'table', blockId: 'table_1',
            rows: [[{ type: 'raw_text', text: 'A' }, { type: 'raw_text', text: 'B' }], [md('*1*'), pt('2')]],
        },
        {
            type: 'data_table', blockId: 'dtable_1', caption: 'data_table',
            rows: [
                [{ type: 'raw_text', text: 'Nazwa' }, { type: 'raw_text', text: 'Liczba' }, { type: 'raw_text', text: 'Akcja' }],
                [{ type: 'raw_text', text: 'jeden' }, { type: 'raw_number', value: 1 }, { type: 'action_cell', element: btn(A.NOOP, 'noop') }],
            ],
        },
        { type: 'data_visualization', blockId: 'dviz_1', title: 'data_visualization', chart: { type: 'pie', segments: [{ label: 'A', value: 2 }, { label: 'B', value: 1 }] } },
        {
            type: 'info_card', blockId: 'info_1',
            rows: [{ background: 'default', elements: [{ type: 'icon', icon: 'info', variant: 'default' }, md('info_card *wiersz*')] }],
        },
        {
            type: 'input', blockId: 'msg_input_block', label: pt('input w wiadomości (Enter)'), optional: true,
            element: { type: 'plain_text_input', actionId: SEL.MSG_INPUT, dispatchActionConfig: ['on_enter_pressed'] },
        },
        {
            type: 'layout', blockId: 'layout_1', label: 'layout',
            rows: [{ items: [{ block: { type: 'section', blockId: 'layout_a', text: md('lewa') } }, { block: { type: 'section', blockId: 'layout_b', text: md('prawa') } }] }],
            fallback: [{ type: 'section', blockId: 'layout_fb', text: md('layout (zapasowo)') }],
        },
        { type: 'task_card', blockId: 'task_1', task_id: 't1', title: 'task_card', status: 'in_progress', details: rt('szczegóły zadania') },
        {
            type: 'plan', blockId: 'plan_1', title: 'plan',
            tasks: [{ task_id: 'p1', title: 'krok 1', status: 'complete' }, { task_id: 'p2', title: 'krok 2', status: 'pending' }],
        },
        {
            type: 'video', blockId: 'video_1', video_url: `${HELPER}/f14-video`, thumbnail_url: IMG, alt_text: 'wideo', title: pt('video'),
            description: pt('blok video'),
        },
    ]);
}

export function efemBlocks(appId: string): LayoutBlock[] {
    return fill(appId, [
        { type: 'section', blockId: 'efem_intro', text: md('Wiadomość *efemeryczna* f14 (widzisz ją tylko ty).') },
        { type: 'actions', blockId: 'efem_actions', elements: [btn(A.OPEN_MODAL, 'Okno (open_modal)', { style: 'primary' }), btn(A.NOOP, 'Nic (noop)')] },
    ]);
}

export function bannerHintBlocks(appId: string): LayoutBlock[] {
    return fill(appId, [
        {
            type: 'section', blockId: 'banner_hint',
            text: md('Apps-Engine 1.69 nie ma typu powierzchni *banner* — baner otwiera tylko odpowiedź na akcję bloku (`banner.open`). Kliknij:'),
        },
        { type: 'actions', blockId: 'banner_hint_actions', elements: [btn(A.BANNER_OPEN, 'Baner (banner_open)', { style: 'primary' })] },
    ]);
}

export function helpBlocks(appId: string): LayoutBlock[] {
    return fill(appId, [
        { type: 'section', blockId: 'help', text: md('Użycie: `/f14 bloki|okno|panel|baner|efem`') },
    ]);
}
