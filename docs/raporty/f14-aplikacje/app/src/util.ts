import type { IModify, IPersistence, IRead } from '@rocket.chat/apps-engine/definition/accessors';
import { RocketChatAssociationModel, RocketChatAssociationRecord } from '@rocket.chat/apps-engine/definition/metadata';
import type { IRoom } from '@rocket.chat/apps-engine/definition/rooms';
import type { LayoutBlock } from '@rocket.chat/ui-kit';
import type { IMeta } from './views';

export const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

function assoc(userId: string): RocketChatAssociationRecord[] {
    return [
        new RocketChatAssociationRecord(RocketChatAssociationModel.USER, userId),
        new RocketChatAssociationRecord(RocketChatAssociationModel.MISC, 'f14-room'),
    ];
}

/** Zapamiętuje ostatni pokój użytkownika — dla akcji/zamknięć, które przychodzą bez pokoju. */
export async function rememberRoom(persis: IPersistence, userId: string, meta: IMeta): Promise<void> {
    if (meta.rid) {
        await persis.updateByAssociations(assoc(userId), meta, true);
    }
}

export async function recallRoom(read: IRead, userId: string): Promise<IMeta> {
    const rows = await read.getPersistenceReader().readByAssociations(assoc(userId));
    return (rows[0] as IMeta) || {};
}

/** Wysyła wiadomość od użytkownika aplikacji do pokoju. */
export async function sendToRoom(
    read: IRead,
    modify: IModify,
    room: IRoom | string | undefined,
    text: string,
    blocks?: LayoutBlock[],
    tmid?: string,
): Promise<string | undefined> {
    const target = typeof room === 'string' ? await read.getRoomReader().getById(room) : room;
    if (!target) {
        return undefined;
    }
    const appUser = await read.getUserReader().getAppUser();
    const builder = modify.getCreator().startMessage().setRoom(target).setText(text).setGroupable(false);
    if (appUser) {
        builder.setSender(appUser);
    }
    if (blocks) {
        builder.setBlocks(blocks);
    }
    if (tmid) {
        builder.setThreadId(tmid);
    }
    return modify.getCreator().finish(builder);
}
