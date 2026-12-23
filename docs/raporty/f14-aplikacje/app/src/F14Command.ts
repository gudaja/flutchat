import type { IHttp, IModify, IPersistence, IRead } from '@rocket.chat/apps-engine/definition/accessors';
import type { ISlashCommand, SlashCommandContext } from '@rocket.chat/apps-engine/definition/slashcommands';
import { UIKitSurfaceType } from '@rocket.chat/apps-engine/definition/uikit';
import type { LayoutBlock } from '@rocket.chat/ui-kit';
import type { FlutchatTestApp } from '../FlutchatTestApp';
import { bannerHintBlocks, barView, blocksCore, blocksExtended, efemBlocks, formView, helpBlocks, IMeta } from './views';
import { rememberRoom, sendToRoom } from './util';

export class F14Command implements ISlashCommand {
    public command = 'f14';
    public i18nParamsExample = 'f14_command_params';
    public i18nDescription = 'f14_command_description';
    public providesPreview = false;

    constructor(private readonly app: FlutchatTestApp) {}

    public async executor(context: SlashCommandContext, read: IRead, modify: IModify, http: IHttp, persis: IPersistence): Promise<void> {
        const appId = this.app.getID();
        const user = context.getSender();
        const room = context.getRoom();
        const tmid = context.getThreadId();
        const triggerId = context.getTriggerId();
        const meta: IMeta = { rid: room.id, tmid };
        const scenario = (context.getArguments()[0] || '').toLowerCase();
        await rememberRoom(persis, user.id, meta);
        this.app.getLogger().info(`/f14 ${scenario}`, { user: user.username, rid: room.id });

        const ephemeral = async (text: string, blocks?: LayoutBlock[]) => {
            const appUser = await read.getUserReader().getAppUser();
            const b = modify.getNotifier().getMessageBuilder().setRoom(room).setText(text);
            if (appUser) {
                b.setSender(appUser);
            }
            if (blocks) {
                b.setBlocks(blocks);
            }
            if (tmid) {
                b.setThreadId(tmid);
            }
            await modify.getNotifier().notifyUser(user, b.getMessage());
        };

        switch (scenario) {
            case 'bloki': {
                await sendToRoom(read, modify, room, 'f14 bloki (1/2)', blocksCore(appId), tmid);
                try {
                    await sendToRoom(read, modify, room, 'f14 bloki (2/2)', blocksExtended(appId), tmid);
                } catch (e) {
                    this.app.getLogger().error('f14 bloki 2/2', e);
                    await sendToRoom(read, modify, room, `f14 bloki (2/2) odrzucone: ${String(e)}`, undefined, tmid);
                }
                return;
            }
            case 'okno':
                if (!triggerId) {
                    return ephemeral('f14: brak triggerId — nie można otworzyć okna');
                }
                await modify.getUiController().openSurfaceView({ ...formView(appId, meta), type: UIKitSurfaceType.MODAL }, { triggerId }, user);
                return;
            case 'panel':
                if (!triggerId) {
                    return ephemeral('f14: brak triggerId — nie można otworzyć panelu');
                }
                await modify.getUiController().openContextualBarView(barView(appId, meta), { triggerId }, user);
                return;
            case 'baner':
                // 1.69 nie ma UIKitSurfaceType.BANNER ani openBanner — baner otwiera akcja `banner_open`.
                await ephemeral('f14 baner', bannerHintBlocks(appId));
                return;
            case 'efem':
                await ephemeral('f14 efem', efemBlocks(appId));
                return;
            default:
                await ephemeral('f14 pomoc', helpBlocks(appId));
        }
    }
}
