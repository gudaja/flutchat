/// Klient REST Rocket.Chat: implementacje RcServerApi i RcRestApi.
library;

export 'src/rest_api.dart' show DioRestApi;
export 'src/server_api.dart' show DioServerApi;
export 'src/urls.dart'
    show
        apiUri,
        normalizeServerAddress,
        protectedFileUrl,
        roomAvatarUrl,
        serverUri,
        userAvatarUrl;
