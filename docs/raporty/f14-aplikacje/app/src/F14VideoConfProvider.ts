import type { IHttp, IModify, IPersistence, IRead } from '@rocket.chat/apps-engine/definition/accessors';
import type { IVideoConferenceOptions, IVideoConfProvider, VideoConfData, VideoConfDataExtended } from '@rocket.chat/apps-engine/definition/videoConfProviders';
import type { IVideoConferenceUser } from '@rocket.chat/apps-engine/definition/videoConferences';
import { HELPER } from './ids';

export class F14VideoConfProvider implements IVideoConfProvider {
    public name = 'f14';
    public capabilities = { mic: true, cam: true, title: true };

    public async isFullyConfigured(read: IRead, modify: IModify, http: IHttp, persis: IPersistence): Promise<boolean> {
        return true;
    }

    public async generateUrl(call: VideoConfData, read: IRead, modify: IModify, http: IHttp, persis: IPersistence): Promise<string> {
        return `${HELPER}/f14-call/${call._id}`;
    }

    public async customizeUrl(
        call: VideoConfDataExtended,
        user: IVideoConferenceUser | undefined,
        options: IVideoConferenceOptions | undefined,
        read: IRead,
        modify: IModify,
        http: IHttp,
        persis: IPersistence,
    ): Promise<string> {
        const base = call.url || `${HELPER}/f14-call/${call._id}`;
        const q = `user=${encodeURIComponent(user ? user.username : '')}&mic=${!!(options && options.mic)}&cam=${!!(options && options.cam)}`;
        return `${base}${base.indexOf('?') >= 0 ? '&' : '?'}${q}`;
    }
}
