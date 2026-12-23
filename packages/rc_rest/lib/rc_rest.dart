/// Klient REST Rocket.Chat: implementacje RcServerApi i RcRestApi.
library;

export 'src/media.dart'
    show
        DioMediaClient,
        ServerMediaUrls,
        contentDispositionFileName,
        safeFileName;
export 'src/rate_limit.dart' show RateLimitPolicy, RetryClock, SystemRetryClock;
export 'src/rest_api.dart' show DioRestApi;
export 'src/server_api.dart' show DioServerApi;
export 'src/urls.dart'
    show
        apiUri,
        normalizeServerAddress,
        protectedFileUrl,
        roomAvatarUrl,
        serverLogo,
        serverUri,
        userAvatarUrl;
