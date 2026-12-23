import type { IAppAccessors, IConfigurationExtend, IHttp, ILogger, IModify, IPersistence, IRead } from '@rocket.chat/apps-engine/definition/accessors';
import { App } from '@rocket.chat/apps-engine/definition/App';
import type { IAppInfo } from '@rocket.chat/apps-engine/definition/metadata';
import type { IRoom } from '@rocket.chat/apps-engine/definition/rooms';
import { RoomTypeFilter, UIActionButtonContext } from '@rocket.chat/apps-engine/definition/ui';
import {
    IUIKitContextualBarResponse,
    IUIKitInteractionHandler,
    IUIKitResponse,
    UIKitActionButtonInteractionContext,
    UIKitBlockInteractionContext,
    UIKitBlockSuggestionInteractionContext,
    UIKitInteractionType,
    UIKitSurfaceType,
    UIKitViewCloseInteractionContext,
    UIKitViewSubmitInteractionContext,
} from '@rocket.chat/apps-engine/definition/uikit';
import type { IUIKitBlockSuggestionResponse } from '@rocket.chat/apps-engine/definition/uikit/IUIKitInteractionType';
import { F14Command } from './src/F14Command';
import { F14VideoConfProvider } from './src/F14VideoConfProvider';
import { A, F, VIEW_BANNER, VIEW_FORM, VIEW_SECOND } from './src/ids';
import { recallRoom, rememberRoom, sendToRoom, sleep } from './src/util';
import { bannerFields, barView, formView, IMeta, parseMeta, secondView } from './src/views';

export class FlutchatTestApp extends App implements IUIKitInteractionHandler {
    constructor(info: IAppInfo, logger: ILogger, accessors: IAppAccessors) {
        super(info, logger, accessors);
    }

    protected async extendConfiguration(configuration: IConfigurationExtend): Promise<void> {
        await configuration.slashCommands.provideSlashCommand(new F14Command(this));

        // Po jednym przycisku w każdym kontekście z 1.69: actionId = btn_<wartość enuma>.
        const contexts = [
            UIActionButtonContext.ROOM_ACTION,
            UIActionButtonContext.MESSAGE_ACTION,
            UIActionButtonContext.MESSAGE_BOX_ACTION,
            UIActionButtonContext.USER_DROPDOWN_ACTION,
            UIActionButtonContext.ROOM_SIDEBAR_ACTION,
        ];
        for (const context of contexts) {
            configuration.ui.registerButton({ actionId: `btn_${context}`, context, labelI18n: `btn_${context}` });
        }
        // Warunki `when`.
        configuration.ui.registerButton({
            actionId: 'btn_admin', context: UIActionButtonContext.ROOM_ACTION, labelI18n: 'btn_admin',
            variant: 'danger', when: { hasOneRole: ['admin'] },
        });
        configuration.ui.registerButton({
            actionId: 'btn_direct', context: UIActionButtonContext.ROOM_ACTION, labelI18n: 'btn_direct',
            when: { roomTypes: [RoomTypeFilter.DIRECT] },
        });
        configuration.ui.registerButton({
            actionId: 'btn_public', context: UIActionButtonContext.ROOM_ACTION, labelI18n: 'btn_public',
            when: { roomTypes: [RoomTypeFilter.PUBLIC_CHANNEL] },
        });
        configuration.ui.registerButton({
            actionId: 'btn_all_roles', context: UIActionButtonContext.ROOM_ACTION, labelI18n: 'btn_all_roles',
            when: { hasAllRoles: ['admin', 'user'] },
        });

        await configuration.videoConfProviders.provideVideoConfProvider(new F14VideoConfProvider());
    }

    private async metaFor(read: IRead, persis: IPersistence, userId: string, room?: IRoom, tmid?: string, raw?: string): Promise<IMeta> {
        if (room) {
            const meta: IMeta = { ...parseMeta(raw), rid: room.id, tmid: tmid || parseMeta(raw).tmid };
            await rememberRoom(persis, userId, meta);
            return meta;
        }
        const fromView = parseMeta(raw);
        return fromView.rid ? fromView : recallRoom(read, userId);
    }

    public async executeBlockActionHandler(
        context: UIKitBlockInteractionContext,
        read: IRead,
        http: IHttp,
        persis: IPersistence,
        modify: IModify,
    ): Promise<IUIKitResponse> {
        const data = context.getInteractionData();
        const r = context.getInteractionResponder();
        const appId = this.getID();
        const viewId = String(data.container.type) === 'view' ? data.container.id : undefined;
        const meta = await this.metaFor(read, persis, data.user.id, data.room, data.threadId);
        this.getLogger().info('f14 blockAction', { actionId: data.actionId, value: data.value, container: data.container });

        switch (data.actionId) {
            case A.OPEN_MODAL:
                return r.openModalViewResponse(formView(appId, meta));
            case A.SLOW:
                await sleep(4000);
                return r.openModalViewResponse(formView(appId, meta));
            case A.VERY_SLOW:
                await sleep(8000);
                return r.openModalViewResponse(formView(appId, meta));
            case A.FAIL:
                throw new Error('f14: fail (akcja bloku)');
            case A.NOOP:
                return r.successResponse();
            case A.UPDATE:
                return r.updateModalViewResponse(
                    viewId === VIEW_SECOND ? secondView(appId, meta, { updated: true }) : formView(appId, meta, { updated: true }),
                );
            case A.PUSH:
                return r.pushModalViewResponse(secondView(appId, meta));
            case A.CLOSE:
                return r.closeModalViewResponse(viewId);
            case A.CLEAR:
                return r.clearModalViewsResponse();
            case A.BAR_OPEN:
                return r.openContextualBarViewResponse(barView(appId, meta));
            case A.BAR_UPDATE:
                return r.updateContextualBarViewResponse(barView(appId, meta, { updated: true }));
            case A.BAR_CLOSE: {
                // Responder 1.69 nie ma closeContextualBar — składamy contextual_bar.close ręcznie.
                const res: IUIKitContextualBarResponse = {
                    success: true,
                    type: UIKitInteractionType.CONTEXTUAL_BAR_CLOSE,
                    triggerId: data.triggerId,
                    appId,
                    view: { ...barView(appId, meta), appId, type: UIKitSurfaceType.CONTEXTUAL_BAR },
                };
                return res;
            }
            case A.BANNER_OPEN:
                // Poza typami 1.69: banner.open z protokołu ui-kit (ServerInteraction), przekazywany klientowi bez zmian.
                return { success: true, type: 'banner.open', triggerId: data.triggerId, appId, ...bannerFields(appId) } as IUIKitResponse;
            case A.BANNER_CLOSE:
                return { success: true, type: 'banner.close', triggerId: data.triggerId, appId, viewId: VIEW_BANNER } as IUIKitResponse;
            default: {
                const value = data.value === undefined ? null : data.value;
                await sendToRoom(read, modify, meta.rid, `f14 wartość: ${JSON.stringify(value)}`, undefined, meta.tmid);
                return r.successResponse();
            }
        }
    }

    public async executeBlockSuggestionHandler(
        context: UIKitBlockSuggestionInteractionContext,
        read: IRead,
        http: IHttp,
        persis: IPersistence,
        modify: IModify,
    ): Promise<IUIKitBlockSuggestionResponse> {
        const q = (context.getInteractionData().value || '').toLowerCase();
        const all = ['alfa', 'beta', 'gamma', 'delta', 'epsilon'];
        const options = all.filter((v) => v.indexOf(q) >= 0).map((v) => ({ text: { type: 'plain_text' as const, text: v }, value: v }));
        return context.getInteractionResponder().optionsResponse({ options });
    }

    public async executeViewSubmitHandler(
        context: UIKitViewSubmitInteractionContext,
        read: IRead,
        http: IHttp,
        persis: IPersistence,
        modify: IModify,
    ): Promise<IUIKitResponse> {
        const data = context.getInteractionData();
        const r = context.getInteractionResponder();
        const view = data.view;
        const state = (view.state || {}) as { [blockId: string]: { [actionId: string]: unknown } };
        const meta = await this.metaFor(read, persis, data.user.id, data.room, data.threadId, view.private_metadata);
        this.getLogger().info('f14 viewSubmit', { viewId: view.id, state });

        if (view.id === VIEW_FORM) {
            const raw = state[F.NAME] ? state[F.NAME][F.NAME] : undefined;
            const name = typeof raw === 'string' ? raw.trim() : '';
            if (!name) {
                return r.viewErrorResponse({ viewId: view.id, errors: { [F.NAME]: 'Pole wymagane' } });
            }
            if (name === 'slow') {
                await sleep(4000);
            }
            if (name === 'fail') {
                throw new Error('f14: fail (viewSubmit)');
            }
        }
        await sendToRoom(read, modify, meta.rid, `f14 formularz ${view.id}: ${JSON.stringify(state)}`, undefined, meta.tmid);
        return r.closeModalViewResponse(view.id);
    }

    public async executeViewClosedHandler(
        context: UIKitViewCloseInteractionContext,
        read: IRead,
        http: IHttp,
        persis: IPersistence,
        modify: IModify,
    ): Promise<IUIKitResponse> {
        const data = context.getInteractionData();
        const view = data.view;
        this.getLogger().info('f14 viewClosed', { viewId: view.id, isCleared: data.isCleared });
        const meta = await this.metaFor(read, persis, data.user.id, data.room, data.threadId, view.private_metadata);
        if (meta.rid) {
            await sendToRoom(read, modify, meta.rid, `f14 zamknięto ${view.id}`, undefined, meta.tmid);
        }
        return context.getInteractionResponder().successResponse();
    }

    public async executeActionButtonHandler(
        context: UIKitActionButtonInteractionContext,
        read: IRead,
        http: IHttp,
        persis: IPersistence,
        modify: IModify,
    ): Promise<IUIKitResponse> {
        const data = context.getInteractionData();
        const room = data.room as IRoom | undefined; // brak w USER_DROPDOWN_ACTION
        const meta = await this.metaFor(read, persis, data.user.id, room, data.threadId);
        if (data.buttonContext === UIActionButtonContext.MESSAGE_ACTION && data.message && data.message.id) {
            meta.mid = data.message.id;
        }
        this.getLogger().info('f14 actionButton', { actionId: data.actionId, context: data.buttonContext, rid: meta.rid, mid: meta.mid });
        return context.getInteractionResponder().openModalViewResponse(formView(this.getID(), meta));
    }
}
