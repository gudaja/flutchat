// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.g.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'flutchat';

  @override
  String get loading => 'Loading…';

  @override
  String get retry => 'Try again';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get back => 'Back';

  @override
  String get serverTitle => 'Connect to a server';

  @override
  String get serverAddressLabel => 'Server address';

  @override
  String get serverAddressHint => 'e.g. chat.company.com';

  @override
  String get serverConnect => 'Next';

  @override
  String get serverChecking => 'Checking the server…';

  @override
  String get serverInsecure =>
      'This connection is not encrypted (http). Your password and messages could be seen on the network.';

  @override
  String serverVersionOutdated(String version, String minimum) {
    return 'This server runs version $version, older than supported ($minimum). Some features may not work.';
  }

  @override
  String get serverVersionUnknown => 'Couldn\'t recognise the server version.';

  @override
  String get certTitle => 'Untrusted server certificate';

  @override
  String get certChangedTitle => 'The server certificate has changed';

  @override
  String certIntro(String host) {
    return 'Couldn\'t verify the identity of $host. It may be a company server with its own certificate, or someone impersonating it. Trust the certificate only if the fingerprint matches the one from your administrator.';
  }

  @override
  String certChangedIntro(String host) {
    return '$host presented a different certificate than the one trusted before. If your administrator didn\'t announce a certificate change, someone may be intercepting the connection.';
  }

  @override
  String get certExpiredTitle => 'Server certificate has expired';

  @override
  String certExpiredIntro(String host, String saved, String expired) {
    return 'The approval for this certificate of $host was saved on $saved, when it was still valid. It expired on $expired, so we ask again. Usually the administrator should replace it; keep trusting it only if you know why it has expired.';
  }

  @override
  String get certAddress => 'Address';

  @override
  String get certSubject => 'Issued to';

  @override
  String get certIssuer => 'Issued by';

  @override
  String get certValidity => 'Valid';

  @override
  String certValidityRange(String from, String to) {
    return 'from $from to $to';
  }

  @override
  String get certNotValidNow =>
      'The certificate has expired or is not valid yet.';

  @override
  String get certFingerprint => 'SHA-256 fingerprint';

  @override
  String get certPreviousFingerprint => 'Previous SHA-256 fingerprint';

  @override
  String get certTrust => 'Trust this certificate';

  @override
  String get certUntrustedNotice =>
      'The server has a certificate the app doesn\'t trust.';

  @override
  String get certSettingsTitle => 'Server certificates';

  @override
  String get certSettingsEmpty =>
      'No saved approvals or certificate files. The approval dialog appears by itself when a server has its own certificate.';

  @override
  String certSettingsPinned(String date) {
    return 'Trusted certificate until $date';
  }

  @override
  String get certSettingsFiles =>
      'Own certificate authority or client certificate';

  @override
  String get certSettingsDeclined =>
      'Rejected until the app is restarted: connections to this server do not work.';

  @override
  String get certReview => 'Show certificate';

  @override
  String certReviewLabel(String hostPort) {
    return 'Show certificate of $hostPort and change the decision';
  }

  @override
  String certRemovePin(String hostPort) {
    return 'Remove approval for $hostPort';
  }

  @override
  String certEdit(String hostPort) {
    return 'Change certificates for $hostPort';
  }

  @override
  String get certSettingsWeb =>
      'In a browser, certificates are managed by the browser. If the server has its own certificate or one from a company authority, open its address in a new tab and accept the certificate, or add the authority in the browser or system settings. The browser also chooses the client certificate.';

  @override
  String get certServerButton => 'Certificates…';

  @override
  String get certServerTitle => 'Server certificates';

  @override
  String get certAuthority => 'Certificate authority (PEM)';

  @override
  String get certAuthorityHelp =>
      'The authority file that issued the server certificate. Applies only to this address.';

  @override
  String get certClient => 'Client certificate (PKCS#12)';

  @override
  String get certClientHelp =>
      'A .p12 or .pfx file with the key, sent only to this server. The file and password are kept in the system password store.';

  @override
  String get certChooseFile => 'Choose file…';

  @override
  String get certRemoveFile => 'Remove';

  @override
  String get certNoFile => 'None';

  @override
  String get certClientPassword => 'File password';

  @override
  String get certClientSave => 'Save certificate';

  @override
  String get certPickFailed => 'Couldn\'t open or read the file.';

  @override
  String get certBadFile => 'This is not a valid certificate file.';

  @override
  String get certBadPassword => 'Wrong password for the certificate file.';

  @override
  String get certNotPersistent =>
      'The system password store is unavailable: the client certificate will be gone after the app closes.';

  @override
  String get certAppliesToNew =>
      'Changes apply at once: any change of a file closes open connections to this server.';

  @override
  String get certProxyUnsupported =>
      'Connections to this server go through a network proxy (HTTPS_PROXY variable). Through a proxy the app does not use its own certificate authority or client certificate: a server with a certificate from your own authority will show the fingerprint approval window, and a server that requires a client certificate will refuse the connection. Add this server to NO_PROXY or start the app without a proxy.';

  @override
  String get certProxyShort =>
      'Through a network proxy (HTTPS_PROXY) these files are not used.';

  @override
  String get mediaRelayFailed =>
      'The local player relay could not be started, so the file was not opened.';

  @override
  String serverLogoLabel(String name) {
    return '$name server logo';
  }

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginChangeServer => 'Change server';

  @override
  String get loginUserLabel => 'Username or email';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginShowPassword => 'Show password';

  @override
  String get loginHidePassword => 'Hide password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginSigningIn => 'Signing in…';

  @override
  String get loginSessionExpired =>
      'Your session has expired. Please sign in again.';

  @override
  String get loginE2eKeysReset =>
      'Your encryption keys were reset and the server signed out all sessions of this account. Log in again.';

  @override
  String get twoFactorTitle => 'Two-factor authentication';

  @override
  String get twoFactorTotp => 'Enter the code from your authenticator app.';

  @override
  String get twoFactorEmail => 'Enter the code sent to you by email.';

  @override
  String get twoFactorEmailSent =>
      'The code has been sent to your email address.';

  @override
  String get twoFactorPassword => 'Confirm with your password.';

  @override
  String get twoFactorCodeLabel => 'Code';

  @override
  String get twoFactorVerify => 'Verify';

  @override
  String get twoFactorResend => 'Send the code again';

  @override
  String get twoFactorChecking => 'Checking the code…';

  @override
  String get errorEmptyAddress => 'Enter the server address.';

  @override
  String get errorInvalidAddress => 'This is not a valid server address.';

  @override
  String get errorEmptyCredentials => 'Enter your username and password.';

  @override
  String get errorEmptyCode => 'Enter the code.';

  @override
  String get errorNetwork =>
      'Cannot reach the server. Check the address and your network.';

  @override
  String get errorNotAServer =>
      'There is no Rocket.Chat server at this address.';

  @override
  String get errorBadCredentials => 'Wrong username or password.';

  @override
  String get loginNotActivated =>
      'Your account is waiting for administrator approval. Try again later or contact the administrator.';

  @override
  String get loginEmailNotVerified =>
      'Please verify your email address: open the link in the email from the server, then sign in again.';

  @override
  String get errorInvalidCode => 'Wrong code. Please try again.';

  @override
  String get errorRateLimited =>
      'Too many attempts. Please try again in a moment.';

  @override
  String errorRateLimitedSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Too many attempts. Please try again in $seconds seconds.',
      one: 'Too many attempts. Please try again in $seconds second.',
    );
    return '$_temp0';
  }

  @override
  String get errorForbidden => 'You are not allowed to do this.';

  @override
  String get errorServer => 'The server rejected the request.';

  @override
  String errorServerCode(String code) {
    return 'The server rejected the request ($code).';
  }

  @override
  String get errorSessionOpen => 'Could not open the account on this device.';

  @override
  String get errorStorage =>
      'Could not read the saved session. Please sign in again.';

  @override
  String get sessionNotPersistent =>
      'The system password store is unavailable. The session will be forgotten when the app closes.';

  @override
  String get roomsSearch => 'Search rooms';

  @override
  String roomsSearchShortcut(String shortcut) {
    return 'Search rooms ($shortcut)';
  }

  @override
  String get roomsSearchClear => 'Clear search';

  @override
  String get roomsGroupFavorites => 'Favorites';

  @override
  String get roomsGroupTeams => 'Teams';

  @override
  String get roomsGroupDiscussions => 'Discussions';

  @override
  String get roomsGroupChannels => 'Channels';

  @override
  String get roomsGroupDirect => 'Direct messages';

  @override
  String get roomsGroupOther => 'Conversations';

  @override
  String get roomsShowList => 'Show room list';

  @override
  String get roomsHideList => 'Close room list';

  @override
  String get roomsNewChat => 'New chat';

  @override
  String get roomsHome => 'Home';

  @override
  String roomsAccount(String name) {
    return 'Account: $name';
  }

  @override
  String get roomsGroupMention => 'Group mentioned';

  @override
  String get roomsPresenceOnline => 'Online';

  @override
  String get roomsPresenceAway => 'Away';

  @override
  String get roomsPresenceBusy => 'Busy';

  @override
  String get roomsPresenceOffline => 'Offline';

  @override
  String get roomsEmpty => 'You are not a member of any room yet.';

  @override
  String roomsNoMatches(String query) {
    return 'No rooms match “$query”.';
  }

  @override
  String get roomsLoadFailed => 'Could not load rooms.';

  @override
  String get roomsGroupInvites => 'Invites';

  @override
  String get roomsGroupUnread => 'Unread';

  @override
  String get roomsDisplay => 'Display';

  @override
  String get roomsActions => 'More actions';

  @override
  String get roomsSortBy => 'Sort by';

  @override
  String get roomsSortActivity => 'Activity';

  @override
  String get roomsSortName => 'Name';

  @override
  String get roomsGroupBy => 'Group by';

  @override
  String get roomsGroupByUnread => 'Unread';

  @override
  String get roomsGroupByFavorites => 'Favorites';

  @override
  String get roomsGroupByType => 'Types';

  @override
  String get roomsSearchServer => 'On the server';

  @override
  String get roomsSearchServerFailed => 'Could not search the server.';

  @override
  String get roomsSearchLoading => 'Searching the server…';

  @override
  String roomsSearchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
      zero: 'No results',
    );
    return '$_temp0';
  }

  @override
  String roomUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread messages',
      one: '$count unread message',
    );
    return '$_temp0';
  }

  @override
  String get roomNewMessages => 'New messages';

  @override
  String get roomMention => 'You were mentioned';

  @override
  String get roomSelect => 'Select a room from the list.';

  @override
  String get roomNotFound => 'Room not found, or you are not a member.';

  @override
  String get roomNotFoundTitle => 'Room not found';

  @override
  String get roomNotFoundSubtitle =>
      'The room does not exist or you may not have access permission.';

  @override
  String get roomNotFoundHome => 'Homepage';

  @override
  String get roomFavoriteAdd => 'Add to favorites';

  @override
  String get roomFavoriteRemove => 'Remove from favorites';

  @override
  String get roomLoadFailed => 'Could not load the conversation.';

  @override
  String get roomEmpty => 'No messages yet. Write the first one.';

  @override
  String get roomHistoryStart => 'Start of the conversation';

  @override
  String get roomHistoryFailed => 'Could not load older messages.';

  @override
  String get roomConnecting => 'Connecting…';

  @override
  String get roomListOffline => 'No connection to the server.';

  @override
  String get roomOffline =>
      'No connection. Messages will be sent when it is back.';

  @override
  String get roomJumpToRecent => 'Jump to recent messages';

  @override
  String roomNewMessagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '$count new message',
    );
    return '$_temp0';
  }

  @override
  String roomAnnouncementLabel(String text) {
    return 'Announcement: $text';
  }

  @override
  String roomUserInfoOf(String name) {
    return 'Information about $name';
  }

  @override
  String get roomMessageIgnored => 'This message was ignored';

  @override
  String roomMessageIgnoredLabel(String name) {
    return '$name: message ignored';
  }

  @override
  String roomMenuOptions(String name) {
    return 'Options for $name';
  }

  @override
  String get roomMenuHide => 'Hide';

  @override
  String get roomMenuMarkRead => 'Mark read';

  @override
  String get roomMenuMarkUnread => 'Mark unread';

  @override
  String get roomMenuFavorite => 'Favorite';

  @override
  String get roomMenuUnfavorite => 'Unfavorite';

  @override
  String get roomMenuLeave => 'Leave';

  @override
  String get roomMenuConfirmTitle => 'Are you sure?';

  @override
  String roomMenuHideChannel(String name) {
    return 'Are you sure you want to hide the channel \"$name\"?';
  }

  @override
  String roomMenuHideGroup(String name) {
    return 'Are you sure you want to hide the private channel \"$name\"?';
  }

  @override
  String roomMenuHideDirect(String name) {
    return 'Are you sure you want to hide the discussion with \"$name\"?';
  }

  @override
  String get roomMenuHideConfirm => 'Yes, hide it!';

  @override
  String get roomMenuDontAsk => 'Don\'t ask me again!';

  @override
  String roomMenuLeaveChannel(String name) {
    return 'Are you sure you want to leave the channel \"$name\"?';
  }

  @override
  String roomMenuLeaveGroup(String name) {
    return 'Are you sure you want to leave the private channel \"$name\"?';
  }

  @override
  String get roomMenuReadAllTitle => 'Clear all unreads?';

  @override
  String get roomMenuReadAllBody =>
      'Are you sure you want to mark all messages in all rooms as read?';

  @override
  String get roomMenuReadAllConfirm => 'Yes, clear all!';

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get shortcutsShow => 'Show keyboard shortcuts';

  @override
  String get shortcutsSearch => 'Open channel / user search';

  @override
  String get shortcutsSearchMessages => 'Search messages in all rooms';

  @override
  String get shortcutsPreviousRoom => 'Previous room in the list';

  @override
  String get shortcutsNextRoom => 'Next room in the list';

  @override
  String get shortcutsRoomMenu =>
      'Room menu in the list (on the selected room)';

  @override
  String get shortcutsReadAll => 'Mark all messages (in all rooms) as read';

  @override
  String get shortcutsEditLast => 'Edit your last message (in an empty field)';

  @override
  String get shortcutsNewLine => 'New line in message';

  @override
  String get shortcutsOr => 'or';

  @override
  String get roomPanelInfo => 'Room information';

  @override
  String get roomPanelUser => 'User info';

  @override
  String get roomPanelThreads => 'Threads';

  @override
  String roomPanelThreadsUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread threads',
      one: '$count unread thread',
    );
    return '$_temp0';
  }

  @override
  String get roomPanelThread => 'Thread';

  @override
  String get roomPanelDiscussions => 'Discussions';

  @override
  String get roomPanelSearch => 'Search messages';

  @override
  String get roomPanelMentions => 'Mentions';

  @override
  String get roomPanelMembers => 'Members';

  @override
  String get roomPanelAddMembers => 'Add members';

  @override
  String get roomPanelFiles => 'Files';

  @override
  String get roomPanelPinned => 'Pinned messages';

  @override
  String get roomPanelStarred => 'Starred messages';

  @override
  String get roomPanelNotifications => 'Notification preferences';

  @override
  String get roomPanelEdit => 'Edit room';

  @override
  String get roomPanelMore => 'Options';

  @override
  String get roomPanelBack => 'Back';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeHighContrast => 'High contrast';

  @override
  String get themeBlack => 'Black';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languagePolish => 'Polski';

  @override
  String get languageEnglish => 'English';

  @override
  String get preferencesTitle => 'Preferences';

  @override
  String get preferencesSaveFailed =>
      'Could not save the change. The previous value was restored.';

  @override
  String get preferencesAppearance => 'Appearance and accessibility';

  @override
  String get preferencesFontSize => 'Font size';

  @override
  String get preferencesDensity => 'Room list density';

  @override
  String get preferencesDensityExtended => 'Extended';

  @override
  String get preferencesDensityMedium => 'Medium';

  @override
  String get preferencesDensityCondensed => 'Condensed';

  @override
  String get preferencesSidebarAvatars => 'Avatars in the room list';

  @override
  String get preferencesPresence => 'User presence';

  @override
  String get preferencesAutoAway => 'Enable auto away';

  @override
  String get preferencesIdleTime => 'Idle time limit';

  @override
  String preferencesMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '$minutes minute',
    );
    return '$_temp0';
  }

  @override
  String get preferencesMessages => 'Messages';

  @override
  String get preferencesClock => 'Time format';

  @override
  String get preferencesByServer => 'Default';

  @override
  String get preferencesClock12 => '12-hour';

  @override
  String get preferencesClock24 => '24-hour';

  @override
  String get preferencesEnter => 'Enter key behavior';

  @override
  String get preferencesEnterNormal => 'Enter sends, Shift+Enter adds a line';

  @override
  String get preferencesEnterAlternative =>
      'Ctrl+Enter sends, Enter adds a line';

  @override
  String get preferencesEnterDesktop => 'Enter sends only on desktop';

  @override
  String get preferencesThreadToChannel => 'Also send thread reply to channel';

  @override
  String get preferencesThreadToChannelDefault => 'Only the first reply';

  @override
  String get preferencesThreadToChannelAlways => 'Always';

  @override
  String get preferencesThreadToChannelNever => 'Never';

  @override
  String get preferencesDisplayAvatars => 'Display avatars';

  @override
  String get preferencesHideUsernames => 'Hide usernames';

  @override
  String get preferencesHideRoles => 'Hide roles';

  @override
  String get preferencesUseEmojis => 'Use emojis';

  @override
  String get preferencesAsciiEmoji => 'Convert ASCII to emoji';

  @override
  String get preferencesAutoImageLoad => 'Auto-load images';

  @override
  String get preferencesCollapseMedia => 'Collapse media by default';

  @override
  String get preferencesMediaDownload => 'Media download';

  @override
  String get preferencesMediaAutoDownload => 'Download automatically';

  @override
  String get preferencesMediaAutoDownloadHint =>
      'Images and video previews in messages, on this device. Tap to load the others.';

  @override
  String get preferencesMediaAlways => 'Wi‑Fi and mobile data';

  @override
  String get preferencesMediaUnmetered => 'Wi‑Fi and wired network only';

  @override
  String get preferencesMediaNever => 'Never';

  @override
  String get preferencesMediaLimit => 'Maximum file size';

  @override
  String get preferencesMediaLimitNone => 'No limit';

  @override
  String get preferencesMediaUpload => 'Sending photos and videos';

  @override
  String get preferencesStripLocation =>
      'Remove location from photos and videos';

  @override
  String get preferencesStripLocationHint =>
      'Before sending, the app removes where it was taken (GPS, city, country) from a copy of the file. The image and other data stay the same. Applies from the next file.';

  @override
  String get preferencesNotifications => 'Notifications';

  @override
  String get preferencesDesktopLevel => 'Desktop notifications';

  @override
  String get preferencesPushLevel => 'Mobile notifications';

  @override
  String get preferencesEmailLevel => 'Email notifications';

  @override
  String get preferencesLevelAll => 'All messages';

  @override
  String get preferencesLevelMentions => 'Mentions';

  @override
  String get preferencesLevelNothing => 'Nothing';

  @override
  String get preferencesUnreadAlert => 'Unread alert';

  @override
  String get preferencesMuteFocused => 'Mute focused conversations';

  @override
  String get preferencesThisDevice => 'On this device';

  @override
  String get preferencesEnableNotifications => 'Enable notifications';

  @override
  String get preferencesNotificationsDenied =>
      'System notifications are blocked in the system or browser settings.';

  @override
  String get preferencesNotificationsUnavailable =>
      'System notifications are unavailable.';

  @override
  String get preferencesSystemNotifications => 'System notifications';

  @override
  String get preferencesHideContent => 'Hide notification content';

  @override
  String get preferencesDeviceSound => 'Notification sound';

  @override
  String get preferencesCloseToTray => 'Close to tray';

  @override
  String get preferencesCloseToTrayHint =>
      'A closed window hides in the tray and messages keep coming. Quit the app with “Quit” in the tray icon menu.';

  @override
  String get preferencesStartupSection => 'Window and startup';

  @override
  String get preferencesLaunchAtStartup => 'Launch at system startup';

  @override
  String get preferencesLaunchAtStartupFailed =>
      'Couldn\'t change the system setting.';

  @override
  String get preferencesLaunchAtStartupApproval =>
      'The system is waiting for your approval: System Settings → General → Login Items.';

  @override
  String get preferencesStartInTray =>
      'When launched at startup, show only the tray icon';

  @override
  String get trayNoticeTitle => 'flutchat is still running in the tray';

  @override
  String get trayNoticeBody =>
      'The closed window is hidden in the tray. You can turn this off in Preferences (“Close to tray”).';

  @override
  String get preferencesSound => 'Sound';

  @override
  String get preferencesNewMessageSound => 'New message';

  @override
  String get preferencesNewRoomSound => 'New room';

  @override
  String get preferencesSoundNone => 'None';

  @override
  String get preferencesVolume => 'Notifications volume';

  @override
  String get preferencesSidebar => 'Sidebar';

  @override
  String get statusCustom => 'Custom status…';

  @override
  String get statusDialogTitle => 'Set your status';

  @override
  String get statusPresence => 'Status';

  @override
  String get statusText => 'Status message';

  @override
  String get statusTextHint => 'You can use emoji.';

  @override
  String get statusClearAfter => 'Clear after';

  @override
  String get statusClearAfterHint => 'Then your default status returns.';

  @override
  String get statusDurationForever => 'Don\'t clear';

  @override
  String get statusDuration30Minutes => '30 minutes';

  @override
  String get statusDuration1Hour => '1 hour';

  @override
  String get statusDurationCustom => 'Choose date and time';

  @override
  String statusUntil(String time) {
    return 'until $time';
  }

  @override
  String get statusSave => 'Save';

  @override
  String get statusSaveFailed => 'Could not change the status.';

  @override
  String get notificationHiddenContent => 'New message';

  @override
  String notificationInvite(String inviter) {
    return '$inviter invited you to a conversation';
  }

  @override
  String get notificationInviteHidden => 'New invitation to a conversation';

  @override
  String get notificationReply => 'Reply';

  @override
  String get notificationReplyPlaceholder => 'Write a reply…';

  @override
  String get notificationOpen => 'Open';

  @override
  String get notificationChannelName => 'Messages';

  @override
  String get notificationChannelDescription => 'New messages and mentions';

  @override
  String get notificationTrayShow => 'Show';

  @override
  String get notificationTrayHide => 'Hide';

  @override
  String get notificationTrayQuit => 'Quit';

  @override
  String get notificationTrayStatus => 'Status';

  @override
  String notificationTrayUnread(String label) {
    return 'Unread: $label';
  }

  @override
  String get logout => 'Sign out';

  @override
  String get logoutConfirmTitle => 'Sign out?';

  @override
  String get logoutConfirmBody =>
      'The account data will be removed from this device.';

  @override
  String get accountTitle => 'Account';

  @override
  String get accountProfile => 'Profile';

  @override
  String get accountSecurity => 'Security';

  @override
  String get accountLoadFailed => 'Could not load the profile.';

  @override
  String get accountSave => 'Save changes';

  @override
  String get accountSaved => 'Changes saved.';

  @override
  String get accountFieldDisabled =>
      'The server doesn\'t allow changing this field.';

  @override
  String accountTooLong(int count) {
    return 'At most $count characters.';
  }

  @override
  String get accountRequired => 'This field is required.';

  @override
  String get accountUnsavedTitle => 'Unsaved changes';

  @override
  String get accountUnsavedBody =>
      'The changes on this page haven\'t been saved and will be lost.';

  @override
  String get accountUnsavedDiscard => 'Discard changes';

  @override
  String get accountUnsavedStay => 'Keep editing';

  @override
  String get accountAvatar => 'Profile picture';

  @override
  String get accountAvatarNew => 'New profile picture (preview)';

  @override
  String get accountAvatarReset => 'Set default avatar';

  @override
  String get accountAvatarUpload => 'Upload picture';

  @override
  String accountAvatarSuggestion(String service) {
    return 'Avatar from $service';
  }

  @override
  String get accountAvatarUrl => 'Use URL for avatar';

  @override
  String get accountAvatarUrlAdd => 'Add URL';

  @override
  String get accountAvatarInvalidUrl => 'Invalid image URL.';

  @override
  String get accountAvatarDiscard => 'Discard the new avatar';

  @override
  String get accountAvatarDisabled =>
      'The server doesn\'t allow changing the avatar.';

  @override
  String get accountName => 'Name';

  @override
  String get accountUsername => 'Username';

  @override
  String get accountUsernameChecking => 'Checking…';

  @override
  String get accountUsernameAvailable => 'Username available.';

  @override
  String get accountUsernameTaken => 'This username is taken.';

  @override
  String get accountUsernameInvalid =>
      'The username contains invalid characters.';

  @override
  String get accountUsernameBlocked => 'This username is blocked.';

  @override
  String get accountNickname => 'Nickname';

  @override
  String get accountBio => 'Bio';

  @override
  String get accountEmail => 'Email';

  @override
  String get accountEmailVerified => 'Email verified';

  @override
  String get accountEmailNotVerified => 'Email not verified';

  @override
  String get accountEmailInvalid => 'Invalid email address.';

  @override
  String get accountEmailResend => 'Resend verification email';

  @override
  String get accountEmailSent => 'Verification email sent.';

  @override
  String accountCustomTooShort(int count) {
    return 'At least $count characters.';
  }

  @override
  String get accountCustomChoose => 'Choose one of the options.';

  @override
  String get accountErrorIdentity => 'This name can\'t be used.';

  @override
  String get accountErrorEmailUnavailable => 'This email is already in use.';

  @override
  String get accountErrorSamePassword =>
      'The new password must differ from the current one.';

  @override
  String get accountErrorPasswordHistory =>
      'This password was used before. Choose another one.';

  @override
  String get accountErrorPasswordPolicy =>
      'The password doesn\'t meet the server\'s rules.';

  @override
  String get accountLogoutOthers => 'Log out from other locations';

  @override
  String get accountLogoutOthersDone => 'Logged out from other locations.';

  @override
  String get accountDelete => 'Delete my account';

  @override
  String get accountDeleteTitle => 'Delete account?';

  @override
  String get accountDeletePassword =>
      'Enter your password to delete your account';

  @override
  String get accountDeleteUsername =>
      'Enter your username to delete your account';

  @override
  String get accountDeleteWarningDelete =>
      'Your account and all your messages will be deleted. This can\'t be undone.';

  @override
  String get accountDeleteWarningKeep =>
      'Your account will be deleted, but your messages will remain visible. This can\'t be undone.';

  @override
  String get accountDeleteWarningUnlink =>
      'Your account will be deleted and your name will be removed from all your messages. This can\'t be undone.';

  @override
  String get accountDeleteNotStarted =>
      'You are being logged out, so the account was not deleted.';

  @override
  String get accountDeleteConfirm => 'Delete account';

  @override
  String get accountDeleteInvalidPassword => 'Invalid password.';

  @override
  String get accountDeleteInvalidUsername => 'Invalid username.';

  @override
  String get accountDeleteOwnerTitle => 'You are the only owner of some rooms';

  @override
  String accountDeleteChangeOwner(String rooms) {
    return 'A new owner will be assigned automatically in: $rooms.';
  }

  @override
  String accountDeleteRemoved(String rooms) {
    return 'These empty rooms will be removed: $rooms.';
  }

  @override
  String get accountPassword => 'Password';

  @override
  String get accountNewPassword => 'New password';

  @override
  String get accountConfirmPassword => 'Confirm password';

  @override
  String get accountPasswordsDiffer => 'Passwords don\'t match.';

  @override
  String get accountPasswordRules => 'The password must meet these rules:';

  @override
  String accountRuleMinLength(int count) {
    return 'at least $count characters';
  }

  @override
  String accountRuleMaxLength(int count) {
    return 'at most $count characters';
  }

  @override
  String accountRuleRepeating(int count) {
    return 'at most $count repeated characters in a row';
  }

  @override
  String get accountRuleLowercase => 'a lowercase letter';

  @override
  String get accountRuleUppercase => 'an uppercase letter';

  @override
  String get accountRuleNumber => 'a number';

  @override
  String get accountRuleSpecial => 'a special character';

  @override
  String accountRuleMet(String rule) {
    return '$rule: met';
  }

  @override
  String accountRuleUnmet(String rule) {
    return '$rule: not met';
  }

  @override
  String get accountPasswordChanged => 'Password changed.';

  @override
  String get accountPasswordDisabled =>
      'The server doesn\'t allow changing the password.';

  @override
  String get accountTotp => 'Two-factor authentication via TOTP';

  @override
  String get accountTotpScan =>
      'Scan the QR code with an authenticator app, such as Google Authenticator or Authy.';

  @override
  String get accountTotpQr => 'QR code for the authenticator app';

  @override
  String get accountTotpManual =>
      'If you can\'t scan the code, enter this key in the app:';

  @override
  String get accountTotpCopyKey => 'Copy key';

  @override
  String get accountTotpCopyLink => 'Copy otpauth link';

  @override
  String get accountTotpCode => 'Code from the app';

  @override
  String get accountTotpOtherSessions =>
      'Your other devices will be logged out when you turn this on.';

  @override
  String get accountTotpEnabled => 'Two-factor authentication enabled.';

  @override
  String get accountTotpDisabled => 'Two-factor authentication disabled.';

  @override
  String get accountTotpDisableTitle =>
      'Turn off authenticator app verification?';

  @override
  String get accountTotpCodeHint =>
      'Enter a code from the app or a backup code.';

  @override
  String get accountBackupCodes => 'Backup codes';

  @override
  String accountBackupCodesRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You have $count codes left.',
      one: 'You have $count code left.',
      zero: 'You have no backup codes left.',
    );
    return '$_temp0';
  }

  @override
  String get accountBackupCodesRegenerate => 'Regenerate codes';

  @override
  String get accountBackupCodesRegenerateHint =>
      'Enter a code from the app. Your current codes will stop working.';

  @override
  String get accountBackupCodesOnce =>
      'Save these codes somewhere safe. Each works once when you can\'t use the app. You won\'t see them again.';

  @override
  String get accountBackupCodesCopy => 'Copy codes';

  @override
  String get accountBackupCodesCopied => 'Codes copied.';

  @override
  String get accountBackupCodesDone => 'I saved the codes';

  @override
  String get accountEmailTwoFactor => 'Two-factor authentication via email';

  @override
  String get accountEmailTwoFactorNeedsVerified =>
      'Verify your email address in the profile first.';

  @override
  String get accountCopied => 'Copied.';

  @override
  String sysUserJoined(String user) {
    return '$user joined the channel';
  }

  @override
  String sysUserLeft(String user) {
    return '$user left the channel';
  }

  @override
  String sysUserJoinedConversation(String user) {
    return '$user joined the conversation';
  }

  @override
  String sysUserJoinedTeam(String user) {
    return '$user joined this team';
  }

  @override
  String sysUserLeftTeam(String user) {
    return '$user left this team';
  }

  @override
  String sysUserAdded(String user, String target) {
    return '$user added $target';
  }

  @override
  String sysUserInvited(String user, String target) {
    return '$user invited $target to the room';
  }

  @override
  String sysUserRejectedInvitation(String user) {
    return '$user rejected the invitation to the room';
  }

  @override
  String sysUserRemoved(String user, String target) {
    return '$user removed $target';
  }

  @override
  String sysRoomRenamed(String user, String name) {
    return '$user changed the room name to $name';
  }

  @override
  String sysWelcome(String user) {
    return 'Welcome, $user.';
  }

  @override
  String get sysMessageRemoved => 'Message removed';

  @override
  String sysUserAddedToTeam(String user, String target) {
    return '$user added @$target to this team';
  }

  @override
  String sysUserRemovedFromTeam(String user, String target) {
    return '$user removed @$target from this team';
  }

  @override
  String sysRoomConvertedToTeam(String user, String room) {
    return '$user converted #$room to a team';
  }

  @override
  String sysRoomConvertedToChannel(String user, String room) {
    return '$user converted #$room to a channel';
  }

  @override
  String sysRoomRemovedFromTeam(String user, String room) {
    return '$user removed #$room from this team';
  }

  @override
  String sysRoomDeletedFromTeam(String user, String room) {
    return '$user deleted #$room';
  }

  @override
  String sysRoomAddedToTeam(String user, String room) {
    return '$user added #$room to this team';
  }

  @override
  String sysUserMuted(String user, String target) {
    return '$user muted $target';
  }

  @override
  String sysUserUnmuted(String user, String target) {
    return '$user unmuted $target';
  }

  @override
  String sysUserBanned(String user, String target) {
    return '$user banned $target';
  }

  @override
  String sysUserUnbanned(String user, String target) {
    return '$user unbanned $target';
  }

  @override
  String sysRoleAdded(String user, String target, String role) {
    return '$user set $target as $role';
  }

  @override
  String sysRoleRemoved(String user, String target, String role) {
    return '$user removed $target as $role';
  }

  @override
  String sysRoleAddedUnknown(String user, String target) {
    return '$user gave a new role to $target';
  }

  @override
  String sysRoleRemovedUnknown(String user, String target) {
    return '$user removed a role from $target';
  }

  @override
  String get roleOwner => 'owner';

  @override
  String get roleModerator => 'moderator';

  @override
  String get roleLeader => 'leader';

  @override
  String sysRoomArchived(String user) {
    return '$user archived the room';
  }

  @override
  String sysRoomUnarchived(String user) {
    return '$user unarchived the room';
  }

  @override
  String sysRoomSetReadOnly(String user) {
    return '$user set the room to read-only';
  }

  @override
  String sysRoomRemovedReadOnly(String user) {
    return '$user removed the read-only permission';
  }

  @override
  String sysRoomAllowedReacting(String user) {
    return '$user allowed reactions';
  }

  @override
  String sysRoomDisallowedReacting(String user) {
    return '$user disallowed reactions';
  }

  @override
  String sysRoomTypeChanged(String user, String type) {
    return '$user changed the room to $type';
  }

  @override
  String sysRoomTypeChangedUnknown(String user) {
    return '$user changed the room type';
  }

  @override
  String get sysRoomTypePublic => 'public';

  @override
  String get sysRoomTypePrivate => 'private';

  @override
  String sysRoomTopicChanged(String user, String topic) {
    return '$user changed the room topic to: $topic';
  }

  @override
  String sysRoomDescriptionChanged(String user, String description) {
    return '$user changed the room description to: $description';
  }

  @override
  String sysRoomAnnouncementChanged(String user, String announcement) {
    return '$user changed the room announcement to: $announcement';
  }

  @override
  String get sysNone => '(none)';

  @override
  String sysRoomAvatarChanged(String user) {
    return '$user changed the room avatar';
  }

  @override
  String sysE2eEnabled(String user) {
    return '$user enabled E2E encryption for this room';
  }

  @override
  String sysE2eDisabled(String user) {
    return '$user disabled E2E encryption for this room';
  }

  @override
  String sysMessagePinned(String user) {
    return '$user pinned a message';
  }

  @override
  String sysDiscussionCreated(String user, String name) {
    return '$user started a discussion: $name';
  }

  @override
  String sysDiscussionCreatedUnnamed(String user) {
    return '$user started a discussion';
  }

  @override
  String sysVideoConference(String user) {
    return '$user started a conference call';
  }

  @override
  String get sysEncrypted => 'Encrypted message';

  @override
  String sysAbacRemovedUser(String user) {
    return '$user was removed by ABAC';
  }

  @override
  String sysAbacRemovedUsers(String user, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members were',
      one: '$count member was',
    );
    return '$user changed the room attributes, and $_temp0 removed by ABAC';
  }

  @override
  String get sysLivechatStarted => 'Chat started';

  @override
  String get sysLivechatClosed => 'Conversation closed';

  @override
  String sysLivechatClosedComment(String comment) {
    return 'Conversation closed: $comment';
  }

  @override
  String get sysLivechatVideoCall => 'New video call request';

  @override
  String get sysLivechatNavigation => 'New visitor navigation';

  @override
  String get sysLivechatTransfer => 'Chat transferred';

  @override
  String get sysLivechatTranscript => 'Chat transcript sent';

  @override
  String get sysOmnichannelOnHold => 'Chat on hold';

  @override
  String get sysOmnichannelResumed => 'On hold chat resumed';

  @override
  String get sysOmnichannelPriority => 'Priority changed';

  @override
  String get sysOmnichannelSla => 'SLA policy changed';

  @override
  String get sysUnknown => 'System message';

  @override
  String get dateToday => 'Today';

  @override
  String get dateYesterday => 'Yesterday';

  @override
  String get messageEdited => 'edited';

  @override
  String messageEditedToday(String time) {
    return 'Edited today at $time';
  }

  @override
  String messageEditedYesterday(String time) {
    return 'Edited yesterday at $time';
  }

  @override
  String messageEditedOn(String date, String time) {
    return 'Edited $date at $time';
  }

  @override
  String messageEditedBy(String edited, String user) {
    return '$edited by $user';
  }

  @override
  String relativeTimeAgo(String time) {
    return '$time ago';
  }

  @override
  String relativeTimeIn(String time) {
    return 'in $time';
  }

  @override
  String relativeTimeSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconds',
      one: '$count second',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '$count hour',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '$count month',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: '$count year',
    );
    return '$_temp0';
  }

  @override
  String get messageTileAddReaction => 'Add reaction';

  @override
  String get messageTileQuote => 'Quote';

  @override
  String get messageTileReplyInThread => 'Reply in thread';

  @override
  String get messageTileThreadOrigin => 'Thread reply';

  @override
  String messageTileThreadOriginOf(String text) {
    return 'Thread reply: $text';
  }

  @override
  String get messageTileReply => 'Reply';

  @override
  String get messageTileForward => 'Forward';

  @override
  String get messageTileMore => 'More';

  @override
  String get messageTileNotSent => 'Not sent';

  @override
  String get messageTileWaiting => 'Waiting for network';

  @override
  String get messageTileRetry => 'Retry';

  @override
  String get messageTileDelete => 'Delete';

  @override
  String get messageTilePinned => 'Pinned';

  @override
  String get messageTileStarred => 'Starred';

  @override
  String get messageTileArchived =>
      'Only on this device: the server deleted it after the retention period';

  @override
  String get messageTileKeptFiles =>
      'File only on this device: the server deleted it after the retention period';

  @override
  String get messageTileUnread => 'Unread messages';

  @override
  String get messageMenuLabel => 'Message actions';

  @override
  String get messageMenuQuickReactions => 'Quick reactions';

  @override
  String get messageMenuOtherReaction => 'Other reaction…';

  @override
  String get messageMenuEdit => 'Edit';

  @override
  String get messageMenuCopyText => 'Copy text';

  @override
  String get messageMenuCopyLink => 'Copy link';

  @override
  String get messageMenuCopied => 'Copied to clipboard.';

  @override
  String get messageMenuPin => 'Pin';

  @override
  String get messageMenuUnpin => 'Unpin';

  @override
  String get messageMenuStar => 'Star';

  @override
  String get messageMenuUnstar => 'Unstar';

  @override
  String get messageMenuMarkUnread => 'Mark unread';

  @override
  String get messageMenuReplyPrivately => 'Reply privately';

  @override
  String get messageMenuReport => 'Report';

  @override
  String get messageMenuDeleteTitle => 'Delete message?';

  @override
  String get messageMenuDeleteBody =>
      'The message will disappear for everyone. This cannot be undone.';

  @override
  String get messageMenuReportTitle => 'Report message';

  @override
  String get messageMenuReportReason => 'Reason for reporting';

  @override
  String get messageMenuReported => 'Report sent.';

  @override
  String get messageMenuPinFailed => 'Could not change the pin.';

  @override
  String get messageMenuStarFailed => 'Could not change the star.';

  @override
  String get messageMenuUnreadFailed => 'Could not mark as unread.';

  @override
  String get messageMenuReportFailed => 'Could not send the report.';

  @override
  String get messageMenuOpenFailed => 'Could not open the conversation.';

  @override
  String get messageMenuForward => 'Forward';

  @override
  String get messageMenuStartDiscussion => 'Start a discussion';

  @override
  String get threadAlsoSendToChannel => 'Also send to channel';

  @override
  String get threadUnavailable =>
      'The message that started this thread was deleted or you have no access to it.';

  @override
  String get threadParentMissing =>
      'The message that started this thread is not on this device.';

  @override
  String get threadLoadFailed => 'Could not load the thread.';

  @override
  String get threadFollowFailed => 'Could not change following of the thread.';

  @override
  String get threadArchived =>
      'This thread is only on this device: the server deleted it after the retention period, so you cannot reply in it.';

  @override
  String get messageListJumpTo => 'Jump to message';

  @override
  String get messageListNotFound => 'Message not found.';

  @override
  String get messageListJumpFailed => 'Could not jump to the message.';

  @override
  String get messageListLoadFailed => 'Could not load the list.';

  @override
  String get messageListSearch => 'Search';

  @override
  String get messageListSearchClear => 'Clear search';

  @override
  String get messageListSearchHint =>
      'You can also search using a regular expression, e.g. /^text\$/i';

  @override
  String messageListFilter(String value) {
    return 'Filter: $value';
  }

  @override
  String get messageListEmptyPinned => 'No pinned messages.';

  @override
  String get messageListEmptyStarred => 'No starred messages.';

  @override
  String get messageListEmptyMentions => 'No mentions of you.';

  @override
  String get messageListEmptySearch => 'No results.';

  @override
  String get messageListEmptyThreads => 'No threads.';

  @override
  String get messageListEmptyDiscussions => 'No discussions.';

  @override
  String get messageListEmptyFiles => 'No files.';

  @override
  String get messageListThreadsAll => 'All';

  @override
  String get messageListThreadsFollowing => 'Following';

  @override
  String get messageListThreadsUnread => 'Unread';

  @override
  String get messageListThreadUnread => 'Unread replies';

  @override
  String get messageListThreadMention => 'Unread mention';

  @override
  String get messageListFilesAll => 'All';

  @override
  String get messageListFilesImages => 'Images';

  @override
  String get messageListFilesVideos => 'Videos';

  @override
  String get messageListFilesAudios => 'Audios';

  @override
  String get messageListFilesTexts => 'Texts';

  @override
  String get messageListFilesDocuments => 'Files';

  @override
  String get discussionNew => 'New discussion';

  @override
  String get discussionParent => 'Parent room';

  @override
  String discussionParentLink(String name) {
    return 'Parent room: $name';
  }

  @override
  String discussionFromMessage(String text) {
    return 'From message: $text';
  }

  @override
  String get discussionCreateFailed => 'Could not create the discussion.';

  @override
  String get forwardTitle => 'Forward message';

  @override
  String get forwardTo => 'Person or channel';

  @override
  String get forwardToHint => 'Type the name of a person or a room';

  @override
  String get forwardSend => 'Forward';

  @override
  String get forwardSent => 'Message forwarded.';

  @override
  String forwardFailed(String names) {
    return 'Could not forward the message to: $names.';
  }

  @override
  String get messageBodyCopyCode => 'Copy code';

  @override
  String get messageBodySpoiler => 'Spoiler, press to reveal';

  @override
  String get contentDownload => 'Download';

  @override
  String get contentDownloadCancel => 'Cancel download';

  @override
  String get contentDownloading => 'Downloading…';

  @override
  String contentDownloadProgress(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get contentDownloadDone => 'Saved';

  @override
  String get contentDownloadDoneProgram =>
      'Saved. This is a program, run it with care.';

  @override
  String get contentDownloadFailed => 'Couldn\'t download the file.';

  @override
  String get contentFileOpen => 'Open file';

  @override
  String get contentFileShowInFolder => 'Show in folder';

  @override
  String get contentFileOpenFailed => 'Couldn\'t open the file.';

  @override
  String get contentFileNoApp =>
      'No app on this device can open this file. You can save it with “Download”.';

  @override
  String get contentImageFailed => 'Couldn\'t load the image.';

  @override
  String get contentImageRetry => 'Reload';

  @override
  String get contentImageUnsupported => 'Preview unavailable';

  @override
  String get contentImageLoad => 'Load image';

  @override
  String contentImageLoadSize(String size) {
    return 'Load image ($size)';
  }

  @override
  String get contentCollapse => 'Collapse';

  @override
  String get contentExpand => 'Expand';

  @override
  String get contentLinkPreview => 'Link preview';

  @override
  String get contentGoToMessage => 'Go to message';

  @override
  String contentViewerPosition(int index, int count) {
    return '$index of $count';
  }

  @override
  String get contentViewerPrevious => 'Previous image';

  @override
  String get contentViewerNext => 'Next image';

  @override
  String contentReactedBy(String emoji, String names) {
    return '$names reacted with $emoji';
  }

  @override
  String get contentReactionYou => 'You';

  @override
  String contentReactionNames(String first, String last) {
    return '$first and $last';
  }

  @override
  String contentReactionMore(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count others',
      one: '$count other',
    );
    return '$names and $_temp0';
  }

  @override
  String get contentViewThread => 'View thread';

  @override
  String contentThreadReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies',
      one: '$count reply',
    );
    return '$_temp0';
  }

  @override
  String get contentFollowThread => 'Follow thread';

  @override
  String get contentUnfollowThread => 'Unfollow thread';

  @override
  String get contentViewDiscussion => 'View discussion';

  @override
  String contentDiscussionMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '$count message',
      zero: 'No messages',
    );
    return '$_temp0';
  }

  @override
  String contentWithTime(String text, String time) {
    return '$text, $time';
  }

  @override
  String get contentLinkCheckTitle => 'Open link?';

  @override
  String contentLinkCheckBody(String host) {
    return 'The link text looks like a different address. The link goes to: $host';
  }

  @override
  String get contentLinkCheckOpen => 'Open';

  @override
  String previewOpen(String name) {
    return 'Preview file $name';
  }

  @override
  String get previewSave => 'Save';

  @override
  String get previewOpenElsewhere => 'Open in another app';

  @override
  String get previewLoading => 'Loading file…';

  @override
  String previewLoadingProgress(int percent) {
    return 'Loading file… $percent%';
  }

  @override
  String get previewCancelled => 'Loading cancelled.';

  @override
  String get previewRetry => 'Retry';

  @override
  String get previewFailed => 'Could not load the file.';

  @override
  String get previewFailedNetwork =>
      'No connection to the server. Check your network and retry.';

  @override
  String get previewFailedForbidden => 'You don\'t have access to this file.';

  @override
  String get previewFailedMissing => 'This file is no longer on the server.';

  @override
  String previewTooLarge(String size, String limit) {
    return 'The file is $size and the preview shows files up to $limit. Save it or open it in another app.';
  }

  @override
  String previewTooLargeUnknown(String limit) {
    return 'The preview shows files up to $limit and this one is larger. Save it or open it in another app.';
  }

  @override
  String get previewNotText =>
      'This file can\'t be shown: it may be damaged or in a different format. Save it or open it in another app.';

  @override
  String get previewPreparing => 'Preparing text…';

  @override
  String get previewEncoding => 'Encoding';

  @override
  String previewEncodingValue(String name) {
    return 'Encoding: $name';
  }

  @override
  String get previewWrap => 'Wrap lines';

  @override
  String get previewLineNumbers => 'Line numbers';

  @override
  String previewLineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '$count line',
    );
    return '$_temp0';
  }

  @override
  String get previewCopyAll => 'Copy all text';

  @override
  String get previewSearch => 'Search in file';

  @override
  String get previewSearchNext => 'Next match';

  @override
  String get previewSearchPrevious => 'Previous match';

  @override
  String get previewSearchClose => 'Close search';

  @override
  String get previewSearchNone => 'No matches';

  @override
  String previewSearchPosition(int index, int count) {
    return '$index of $count';
  }

  @override
  String previewSearchPositionMore(int index, int count) {
    return '$index of over $count';
  }

  @override
  String get previewNoHighlight => 'Large file: no syntax highlighting.';

  @override
  String get previewRowsTruncated =>
      'The file has too many lines: only its beginning is shown.';

  @override
  String get previewFormatted => 'Formatted';

  @override
  String get previewSource => 'Source';

  @override
  String get previewMarkdownTooLarge =>
      'The file is too large to format, showing the source.';

  @override
  String previewImageAddress(String url) {
    return 'image from $url';
  }

  @override
  String get previewImageShow => 'Show image';

  @override
  String get model3dPreparing => 'Preparing the model…';

  @override
  String get model3dCorrupted =>
      'Couldn\'t read the model: the file is damaged or in a different format. Save it or open it in another app.';

  @override
  String get model3dEmpty => 'This file has no triangles to show.';

  @override
  String model3dTooMany(String limit) {
    return 'The model has more than $limit triangles, the most the preview shows. Save it or open it in a 3D modelling app.';
  }

  @override
  String model3dTooLargeUnpacked(String size, String limit) {
    return 'Unpacked, this 3MF file would take more than $size, and the preview unpacks at most $limit. Save it or open it in another app.';
  }

  @override
  String get model3dCycle =>
      'The 3MF file is damaged: parts of the model refer to themselves. Save it or open it in another app.';

  @override
  String model3dDimensions(String x, String y, String z) {
    return '$x × $y × $z';
  }

  @override
  String model3dDimensionsUnit(String x, String y, String z, String unit) {
    return '$x × $y × $z $unit';
  }

  @override
  String model3dUnit(String unit) {
    String _temp0 = intl.Intl.selectLogic(unit, {
      'micron': 'µm',
      'millimeter': 'mm',
      'centimeter': 'cm',
      'meter': 'm',
      'inch': 'in',
      'foot': 'ft',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String model3dNoUnit(String format) {
    return '$format files don\'t store a unit';
  }

  @override
  String model3dTriangles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString triangles',
      one: '$countString triangle',
    );
    return '$_temp0';
  }

  @override
  String model3dSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skipped $countString broken triangles',
      one: 'Skipped $countString broken triangle',
    );
    return '$_temp0 (invalid coordinates or zero area).';
  }

  @override
  String get model3dTruncated =>
      'The file is truncated: only what could be read is shown.';

  @override
  String get model3dSimplified => 'The model is simplified while it rotates.';

  @override
  String get model3dTooComplex =>
      'The model is too complex for the preview: the file has too many elements or assembly parts. Save it or open it in another app.';

  @override
  String get model3dNoSolids =>
      'This STEP file has no solids or surfaces to show (it may be just a 2D drawing or curves). Save it or open it in a CAD program.';

  @override
  String get model3dUnsupportedGeometry =>
      'The preview cannot show any face of this model: it uses surface types the preview does not know. Save it or open it in a CAD program.';

  @override
  String model3dSkippedFaces(int count, String total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'skipped $countString faces',
      one: 'skipped $countString face',
    );
    return 'The model is incomplete: $_temp0 of $total that the preview cannot show. To see all of it, use “Save” or “Open in another app” and a CAD program.';
  }

  @override
  String get model3dInterrupted =>
      'The model is incomplete: computing stopped at the time limit and only part is shown. To see all of it, use “Save” or “Open in another app” and a CAD program.';

  @override
  String get model3dLimited =>
      'The model is incomplete: it exceeds the preview triangle limit and only part is shown. To see all of it, use “Save” or “Open in another app” and a CAD program.';

  @override
  String model3dDescription(String name, String dimensions, String triangles) {
    return '3D model $name: $dimensions, $triangles';
  }

  @override
  String get model3dHint =>
      'Drag to rotate; pan with two fingers, the right button or Shift; zoom with the wheel or a pinch. Arrow keys rotate, Shift with arrows pans, plus and minus zoom, 0 fits, 1 to 4 change the view, E toggles edges.';

  @override
  String get model3dView => 'View';

  @override
  String get model3dViewFront => 'front';

  @override
  String get model3dViewTop => 'top';

  @override
  String get model3dViewSide => 'side';

  @override
  String get model3dViewIso => 'isometric';

  @override
  String get model3dViewCustom => 'custom';

  @override
  String model3dViewValue(String view, int percent) {
    return 'View $view, zoom $percent%';
  }

  @override
  String get model3dFit => 'Fit to window';

  @override
  String get model3dZoomIn => 'Zoom in';

  @override
  String get model3dZoomOut => 'Zoom out';

  @override
  String get model3dRotateLeft => 'Rotate left';

  @override
  String get model3dRotateRight => 'Rotate right';

  @override
  String get model3dRotateUp => 'Rotate up';

  @override
  String get model3dRotateDown => 'Rotate down';

  @override
  String get model3dPanLeft => 'Pan left';

  @override
  String get model3dPanRight => 'Pan right';

  @override
  String get model3dPanUp => 'Pan up';

  @override
  String get model3dPanDown => 'Pan down';

  @override
  String get model3dPanMode => 'Pan instead of rotate';

  @override
  String get model3dEdges => 'Edges';

  @override
  String get drawingPreparing => 'Preparing the drawing…';

  @override
  String get drawingFailed =>
      'Could not read the drawing. Save it or open it in another app.';

  @override
  String get drawingFit => 'Fit to window';

  @override
  String get drawingZoomIn => 'Zoom in';

  @override
  String get drawingZoomOut => 'Zoom out';

  @override
  String get drawingLayers => 'Layers';

  @override
  String get drawingDarkBackground => 'Dark background';

  @override
  String get drawingModel => 'Model';

  @override
  String get drawingPaper => 'Paper';

  @override
  String drawingFormat(String version) {
    return 'DXF, $version';
  }

  @override
  String drawingFormatBinary(String version) {
    return 'binary DXF, $version';
  }

  @override
  String drawingFormatDwg(String version) {
    return 'DWG, $version';
  }

  @override
  String drawingSizeUnit(String width, String height, String unit) {
    return '$width × $height $unit';
  }

  @override
  String drawingSizeNoUnit(String width, String height) {
    return '$width × $height, unit not set in the file';
  }

  @override
  String get drawingEmpty => 'the drawing is empty';

  @override
  String drawingEntityCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entities',
      one: '$count entity',
    );
    return '$_temp0';
  }

  @override
  String drawingLayerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count layers',
      one: '$count layer',
    );
    return '$_temp0';
  }

  @override
  String drawingDescription(
    String name,
    String size,
    String entities,
    String layers,
  ) {
    return 'Drawing $name: $size, $entities, $layers';
  }

  @override
  String drawingSkipped(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skipped $count entities: $list.',
      one: 'Skipped $count entity: $list.',
    );
    return '$_temp0';
  }

  @override
  String get drawingSkipInvalid => 'damaged data';

  @override
  String get drawingSkipSelfInsert => 'block inserting itself';

  @override
  String get drawingSkipDepth => 'blocks nested too deep';

  @override
  String get drawingSkipLimit => 'over the preview limit';

  @override
  String get drawingSkipMissingBlock => 'missing block definition';

  @override
  String get drawingSkipXref => 'reference to another file';

  @override
  String get drawingSkipSplineTooLarge => 'spline too large';

  @override
  String get drawingSkipViewport => 'viewport contents not seen from above';

  @override
  String drawingApproxGradient(int count) {
    return 'Gradients shown as solid fills: $count.';
  }

  @override
  String drawingApproxPattern(int count) {
    return 'Hatches shown as outlines (pattern too dense or not described): $count.';
  }

  @override
  String drawingFarElements(String action) {
    return 'A few elements lie far from the rest of the drawing. The “$action” button switches between the main part and everything.';
  }

  @override
  String get drawingTruncated =>
      'The file is cut short or damaged: only the part that could be read is shown.';

  @override
  String get drawingLimited =>
      'The drawing is over the preview limit: only a part is shown. Open it in another app to see all of it.';

  @override
  String get drawingEncodingProblem =>
      'Some letters could not be read (unsupported text encoding).';

  @override
  String drawingLayersTitle(int count) {
    return 'Layers ($count)';
  }

  @override
  String get drawingLayersShowAll => 'Show all';

  @override
  String get drawingLayersHideAll => 'Hide all';

  @override
  String get drawingLayersClose => 'Close the layer list';

  @override
  String get drawingLayerOff => 'off in the file';

  @override
  String get drawingLayerFrozen => 'frozen in the file';

  @override
  String dwgVersion(String name, String code) {
    return 'DWG drawing from $name ($code)';
  }

  @override
  String dwgVersionUnknown(String code) {
    return 'DWG drawing, version $code';
  }

  @override
  String get dwgThumbnailOnly =>
      'This is only the thumbnail stored in the file. To see all of it, use “Save” or “Open in another app” and a CAD program.';

  @override
  String get dwgNoThumbnail =>
      'This DWG file has no stored thumbnail. To see the drawing, use “Save” or “Open in another app” and a CAD program.';

  @override
  String get dwgWmfOnly =>
      'This DWG file only has a WMF thumbnail, which the preview does not show. To see the drawing, use “Save” or “Open in another app” and a CAD program.';

  @override
  String get dwgDamaged =>
      'The thumbnail in this file cannot be read. To see the drawing, use “Save” or “Open in another app” and a CAD program.';

  @override
  String get dwgOldVersion =>
      'DWG files older than AutoCAD R13 have no thumbnail. To see the drawing, use “Save” or “Open in another app” and a CAD program.';

  @override
  String dwgThumbnailLabel(String name) {
    return 'Thumbnail of drawing $name';
  }

  @override
  String get dwgReadUnsupportedVersion =>
      'The preview reads DWG drawings in the AutoCAD 2000 to AutoCAD 2018 formats, and this file has a different format.';

  @override
  String get dwgReadEncrypted =>
      'The drawing is password protected, so the preview cannot read it.';

  @override
  String get dwgReadTooLarge =>
      'The drawing is too large to show on this device.';

  @override
  String get dwgReadDamaged =>
      'The drawing cannot be read: the file is damaged or saved in a way the preview does not know.';

  @override
  String get dwgReadFailed => 'The drawing could not be read.';

  @override
  String get downloadsTitle => 'Downloads';

  @override
  String downloadsRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Downloads ($count in progress)',
      one: 'Downloads ($count in progress)',
    );
    return '$_temp0';
  }

  @override
  String get downloadsEmpty => 'Nothing downloaded yet.';

  @override
  String get downloadsDone => 'Saved';

  @override
  String get downloadsFailed => 'Download failed';

  @override
  String get downloadsInterrupted => 'Interrupted when the app closed';

  @override
  String get downloadsCancelled => 'Cancelled';

  @override
  String get downloadsMissing =>
      'The file is not where it was saved: moved or deleted';

  @override
  String get downloadsPreview => 'Preview';

  @override
  String get downloadsRemoveEntry => 'Remove from list';

  @override
  String get downloadsClearFinished => 'Remove finished from list';

  @override
  String get downloadsDeleteFile => 'Delete file from disk';

  @override
  String get downloadsDeleteFileTitle => 'Delete the file?';

  @override
  String downloadsDeleteFileBody(String name) {
    return 'The file $name will be removed from the disk. This can\'t be undone.';
  }

  @override
  String get downloadsDeleteFileFailed => 'Could not delete the file.';

  @override
  String downloadsDeleteFileChanged(String name) {
    return 'The file $name at this location changed after the download, so it was not deleted.';
  }

  @override
  String downloadsActions(String name) {
    return 'Actions for $name';
  }

  @override
  String get commandsTitle => 'Commands';

  @override
  String get commandEphemeral => 'Only you can see this message';

  @override
  String get commandDismiss => 'Dismiss';

  @override
  String get commandPreviewLoading => 'Loading preview…';

  @override
  String get commandNoPreview => 'No preview';

  @override
  String get commandPreviewFailed => 'Couldn\'t load preview';

  @override
  String get commandRunning => 'Running command…';

  @override
  String commandRoomNotFound(String name) {
    return 'Room $name not found.';
  }

  @override
  String get uiKitSelect => 'Select';

  @override
  String get uiKitDate => 'Select a date';

  @override
  String get uiKitTime => 'Select a time';

  @override
  String get uiKitShowMore => 'Show more';

  @override
  String get uiKitVideoConference => 'Video call';

  @override
  String get uiKitUnsupported => 'This action isn\'t supported yet.';

  @override
  String get uiKitFromApp => 'From an app';

  @override
  String get uiKitAppPanel => 'App';

  @override
  String get uiKitApps => 'Apps';

  @override
  String get uiKitCallStart => 'Start a call';

  @override
  String uiKitCallStartIn(String name) {
    return 'Start a call: $name';
  }

  @override
  String get uiKitCallStartButton => 'Start call';

  @override
  String get uiKitCalling => 'Calling';

  @override
  String uiKitCallingTo(String name) {
    return 'Calling $name';
  }

  @override
  String get uiKitCallIncoming => 'Incoming call from';

  @override
  String uiKitCallIncomingFrom(String name) {
    return 'Incoming call from $name';
  }

  @override
  String get uiKitCallAccept => 'Accept';

  @override
  String get uiKitCallDecline => 'Decline';

  @override
  String get uiKitCallMute => 'Mute and dismiss';

  @override
  String get uiKitCallMic => 'Microphone';

  @override
  String get uiKitCallCam => 'Camera';

  @override
  String get uiKitCallEnded => 'Call ended';

  @override
  String get uiKitCallAgain => 'Call again';

  @override
  String get uiKitCallBack => 'Call back';

  @override
  String get uiKitCallNotAnswered => 'Call was not answered';

  @override
  String get uiKitCallWaiting => 'Waiting for answer';

  @override
  String get uiKitCallOngoing => 'Call ongoing';

  @override
  String get uiKitCallJoin => 'Join';

  @override
  String get uiKitCallJoined => 'joined';

  @override
  String uiKitCallJoinedMore(int count) {
    return '+$count joined';
  }

  @override
  String uiKitCallJoinedNames(String names) {
    return 'Joined: $names';
  }

  @override
  String get uiKitCallNoProvider =>
      'Video calls aren\'t configured on this server.';

  @override
  String get uiKitCallFailed => 'Couldn\'t connect to the call.';

  @override
  String get uiKitCallAcceptFailed => 'Couldn\'t accept the call.';

  @override
  String get uiKitCallCanceled => 'The caller ended the call.';

  @override
  String mediaPlay(String name) {
    return 'Play $name';
  }

  @override
  String mediaPause(String name) {
    return 'Pause $name';
  }

  @override
  String get mediaPosition => 'Playback position';

  @override
  String mediaSpeed(String speed) {
    return 'Playback speed: $speed';
  }

  @override
  String get mediaFailed => 'Couldn\'t play the file.';

  @override
  String get mediaFullScreen => 'Full screen';

  @override
  String get mediaExitFullScreen => 'Exit full screen';

  @override
  String typingOne(String name) {
    return '$name is typing…';
  }

  @override
  String typingTwo(String first, String second) {
    return '$first and $second are typing…';
  }

  @override
  String typingThree(String first, String second, String third) {
    return '$first, $second and $third are typing…';
  }

  @override
  String typingMany(String first, String second, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count others',
      one: '$count other',
    );
    return '$first, $second and $_temp0 are typing…';
  }

  @override
  String get writeBlockLeft =>
      'You left this room. This is only the history kept on this device.';

  @override
  String get writeBlockArchived => 'This room is archived.';

  @override
  String get writeBlockBlockedByMe =>
      'You blocked this user. Unblock them to send messages.';

  @override
  String get writeBlockBlockedByOther =>
      'You cannot send messages to this user.';

  @override
  String get writeBlockReadOnly => 'This room is read-only.';

  @override
  String get writeBlockMuted => 'You have been muted in this room.';

  @override
  String get actionRetryFailed => 'Could not send the message.';

  @override
  String get actionDiscardFailed => 'Could not discard the unsent message.';

  @override
  String get actionEditFailed => 'Could not save the changes.';

  @override
  String get actionDeleteFailed => 'Could not delete the message.';

  @override
  String get actionReactFailed => 'Could not update the reaction.';

  @override
  String get errorMessageTooLong => 'The message is too long.';

  @override
  String get errorEditingBlocked => 'This message can no longer be edited.';

  @override
  String get errorDeletingBlocked => 'This message can no longer be deleted.';

  @override
  String get previewNoMessages => 'No messages yet';

  @override
  String previewYou(String text) {
    return 'You: $text';
  }

  @override
  String previewAuthor(String author, String text) {
    return '$author: $text';
  }

  @override
  String get previewAttachment => 'Sent an attachment';

  @override
  String get previewMessage => 'Message';

  @override
  String a11yAuthorTime(String author, String time) {
    return '$author, $time';
  }

  @override
  String a11yReactions(String list) {
    return 'Reactions: $list';
  }

  @override
  String a11yReaction(String emoji, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '$count person',
    );
    return '$emoji: $_temp0';
  }

  @override
  String a11yThreadReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count thread replies',
      one: '$count thread reply',
    );
    return '$_temp0';
  }

  @override
  String get a11yEdited => 'Edited';

  @override
  String get a11ySending => 'Sending';

  @override
  String get a11yNotSent => 'Not sent';

  @override
  String get a11yWaiting => 'Waiting for network';

  @override
  String get a11yImage => 'Image';

  @override
  String get a11yAudio => 'Audio';

  @override
  String get a11yVideo => 'Video';

  @override
  String get a11yFile => 'File';

  @override
  String get a11yQuote => 'Quote';

  @override
  String a11yAttachmentNamed(String kind, String name) {
    return '$kind: $name';
  }

  @override
  String get directorySearchHint => 'Search people and rooms';

  @override
  String get directorySectionMyRooms => 'My rooms';

  @override
  String get directorySectionPeople => 'People';

  @override
  String get directorySectionChannels => 'Other channels';

  @override
  String get directoryEmptyQuery => 'Type the name of a person or room.';

  @override
  String get directorySearching => 'Searching…';

  @override
  String directoryNoResults(String query) {
    return 'No results for “$query”.';
  }

  @override
  String get directorySearchFailed => 'Search failed.';

  @override
  String directorySelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people selected',
      one: '$count person selected',
    );
    return '$_temp0';
  }

  @override
  String directoryLimit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count other people',
      one: '$count other person',
    );
    return 'A group conversation can include at most $_temp0.';
  }

  @override
  String get directoryStartConversation => 'Start conversation';

  @override
  String get directoryOpenFailed => 'Could not open the conversation.';

  @override
  String get directoryTitle => 'New conversation';

  @override
  String get directoryClearSearch => 'Clear';

  @override
  String get directoryHelp =>
      'Select one person to message them directly, or several to start a group conversation.';

  @override
  String composerPlaceholder(String room) {
    return 'Message $room';
  }

  @override
  String get composerSend => 'Send';

  @override
  String get composerSendFailed => 'Could not send the message.';

  @override
  String get composerEditing => 'Editing message';

  @override
  String get composerEditingHint => 'Esc to cancel · Enter to save';

  @override
  String get composerToolbar => 'Formatting';

  @override
  String get composerMoreFormatting => 'More formatting';

  @override
  String get composerBold => 'Bold';

  @override
  String get composerItalic => 'Italic';

  @override
  String get composerStrike => 'Strikethrough';

  @override
  String get composerInlineCode => 'Inline code';

  @override
  String get composerCodeBlock => 'Code block';

  @override
  String get composerBulletedList => 'Bulleted list';

  @override
  String get composerNumberedList => 'Numbered list';

  @override
  String get composerLink => 'Link';

  @override
  String composerCounter(int length, int max) {
    return '$length / $max';
  }

  @override
  String get composerEmoji => 'Emoji';

  @override
  String get composerAttach => 'Attach files';

  @override
  String get composerSuggestionsPeople => 'People';

  @override
  String get composerSuggestionsRooms => 'Channels';

  @override
  String get composerSuggestionsEmoji => 'Emoji';

  @override
  String get composerSuggestionRecent => 'Suggestion from recent messages';

  @override
  String get composerMentionAll => 'Notify all in this room';

  @override
  String get composerMentionHere => 'Notify active users in this room';

  @override
  String get composerRemoveQuote => 'Remove quote';

  @override
  String get composerQuoteUnavailable => 'Message unavailable';

  @override
  String get composerDropFiles => 'Drop files to upload';

  @override
  String get composerPickFailed => 'Couldn\'t read the files.';

  @override
  String get attachTakePhoto => 'Take photo';

  @override
  String get attachRecordVideo => 'Record video';

  @override
  String get attachGallery => 'Photos and videos';

  @override
  String get attachFiles => 'Files';

  @override
  String get attachCameraDenied =>
      'The app has no access to the camera. You can allow it in the system settings.';

  @override
  String get attachPhotosDenied =>
      'The app has no access to your photos. You can allow it in the system settings.';

  @override
  String get attachNoCamera => 'This device has no camera app.';

  @override
  String get composerLinkTitle => 'Add link';

  @override
  String get composerLinkText => 'Text';

  @override
  String get composerLinkUrl => 'URL';

  @override
  String get composerLinkUrlRequired => 'URL is required';

  @override
  String get composerLinkUrlInvalid => 'Invalid URL';

  @override
  String get composerLinkAdd => 'Add';

  @override
  String get voiceRecord => 'Audio message';

  @override
  String get voiceRecorder => 'Audio recorder';

  @override
  String get voiceCancel => 'Cancel recording';

  @override
  String get voiceFinish => 'Finish recording and send';

  @override
  String get voiceRecordingDisabled => 'Audio messages are disabled';

  @override
  String get voiceUploadDisabled => 'File upload is disabled';

  @override
  String get voiceTypeNotAllowed => 'The server does not accept recordings';

  @override
  String get voicePermissionDenied => 'Microphone access is needed';

  @override
  String get voicePermissionPermanentlyDenied =>
      'Microphone access is off. Turn it on in system settings.';

  @override
  String get voiceUnavailable => 'Recording isn\'t available on this device';

  @override
  String get voiceUnavailableLinux =>
      'Recording isn\'t available: it needs parecord and pactl (the pulseaudio-utils package), ffmpeg and a running sound server.';

  @override
  String get voiceTooShort => 'The recording is too short';

  @override
  String get voiceTooLarge => 'The recording exceeds the file size limit';

  @override
  String get voiceLimitReached =>
      'Recording limit reached. Send or discard the recording.';

  @override
  String get voiceInterrupted =>
      'Recording interrupted. Send or discard the recording.';

  @override
  String get voiceDiscarded => 'Recording stopped. The recording was not sent.';

  @override
  String get emojiPicker => 'Emoji picker';

  @override
  String get emojiSearch => 'Search';

  @override
  String get emojiRecent => 'Recently used';

  @override
  String get emojiRecentEmpty => 'No emojis found';

  @override
  String get emojiCustom => 'Custom';

  @override
  String get emojiSearchEmpty => 'No matching emoji';

  @override
  String get emojiGroupSmileys => 'Smileys & People';

  @override
  String get emojiGroupNature => 'Animals & Nature';

  @override
  String get emojiGroupFood => 'Food & Drink';

  @override
  String get emojiGroupActivities => 'Activity';

  @override
  String get emojiGroupTravel => 'Travel & Places';

  @override
  String get emojiGroupObjects => 'Objects';

  @override
  String get emojiGroupSymbols => 'Symbols';

  @override
  String get emojiGroupFlags => 'Flags';

  @override
  String get emojiSkinTone => 'Skin tone';

  @override
  String get emojiSkinToneDefault => 'Default';

  @override
  String emojiSkinToneValue(int tone) {
    return 'Tone $tone';
  }

  @override
  String get uploadRejectedDisabled =>
      'File uploads are disabled on this server.';

  @override
  String get uploadRejectedDirect => 'Files can\'t be sent in direct messages.';

  @override
  String uploadRejectedEmpty(String name) {
    return '$name is empty.';
  }

  @override
  String uploadRejectedTooLarge(String name, String max) {
    return '$name is larger than $max.';
  }

  @override
  String uploadRejectedType(String name) {
    return 'The server doesn\'t accept this file type ($name).';
  }

  @override
  String get uploadQueued => 'Waiting…';

  @override
  String uploadProgress(int percent) {
    return 'Uploading… $percent%';
  }

  @override
  String get uploadConfirming => 'Creating message…';

  @override
  String get uploadUncertain => 'Not sure the file was sent. Retry to check.';

  @override
  String get uploadFailed => 'Couldn\'t send the file.';

  @override
  String get uploadCancelled => 'Upload cancelled';

  @override
  String uploadRetryNamed(String name) {
    return 'Retry $name';
  }

  @override
  String uploadCancelNamed(String name) {
    return 'Cancel $name';
  }

  @override
  String uploadDismissNamed(String name) {
    return 'Dismiss $name';
  }

  @override
  String get uploadPreparing => 'Removing location…';

  @override
  String get uploadLocationFailed =>
      'Couldn\'t remove the location from this file, so it wasn\'t sent.';

  @override
  String get uploadSendWithLocation => 'Send with location';

  @override
  String uploadSendWithLocationNamed(String name) {
    return 'Send $name with location';
  }

  @override
  String get uploadsLabel => 'Uploads';

  @override
  String uploadDialogTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Upload $count files',
      one: 'Upload file',
    );
    return '$_temp0';
  }

  @override
  String uploadRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get uploadDescription => 'Description';

  @override
  String get uploadDescriptionHint => 'File description (optional)';

  @override
  String get roomInfoHide => 'Hide';

  @override
  String get roomInfoReopen => 'Show in list';

  @override
  String get roomInfoEdit => 'Edit';

  @override
  String get roomInfoLeave => 'Leave';

  @override
  String get roomInfoArchive => 'Archive';

  @override
  String get roomInfoUnarchive => 'Unarchive';

  @override
  String get roomInfoDelete => 'Delete';

  @override
  String get roomInfoMore => 'More room actions';

  @override
  String get roomInfoHideTitle => 'Hide room?';

  @override
  String roomInfoHideBody(String name) {
    return '$name will disappear from your list. It comes back when someone writes or you open it from the directory.';
  }

  @override
  String get roomInfoLeaveTitle => 'Leave room?';

  @override
  String roomInfoLeaveBody(String name) {
    return 'Are you sure you want to leave the room $name?';
  }

  @override
  String get roomInfoArchiveTitle => 'Archive room?';

  @override
  String roomInfoArchiveBody(String name) {
    return 'Nobody will be able to write in $name until it is unarchived.';
  }

  @override
  String get roomInfoUnarchiveTitle => 'Unarchive room?';

  @override
  String roomInfoUnarchiveBody(String name) {
    return 'People will be able to write in $name again.';
  }

  @override
  String get roomInfoDeleteTitle => 'Delete room?';

  @override
  String roomInfoDeleteBody(String name) {
    return '$name and all its messages will be deleted. This can\'t be undone.';
  }

  @override
  String get roomInfoTeamTitle => 'Team info';

  @override
  String get roomInfoLastOwner =>
      'You are the last owner. Make someone else an owner before leaving.';

  @override
  String get roomInfoArchived => 'Archived';

  @override
  String get roomInfoDescription => 'Description';

  @override
  String get roomInfoAnnouncement => 'Announcement';

  @override
  String get roomInfoTopic => 'Topic';

  @override
  String get roomInfoLoadFailed => 'Couldn\'t load room information.';

  @override
  String get roomEditAvatarUpload => 'Upload avatar';

  @override
  String get roomEditAvatarReset => 'Reset to default';

  @override
  String get roomEditName => 'Name';

  @override
  String get roomEditNameRequired => 'Enter a name';

  @override
  String get roomEditNameTaken => 'This name is taken';

  @override
  String get roomEditNameInvalid => 'The name contains invalid characters';

  @override
  String get roomEditTopic => 'Topic';

  @override
  String get roomEditAnnouncement => 'Announcement';

  @override
  String get roomEditDescription => 'Description';

  @override
  String get roomEditPrivate => 'Private';

  @override
  String get roomEditPrivateHint => 'People can only join when invited.';

  @override
  String get roomEditReadOnly => 'Read-only';

  @override
  String get roomEditReadOnlyHint => 'Only people with permission can write.';

  @override
  String get roomEditReactWhenReadOnly => 'Reactions when read-only';

  @override
  String get roomEditPassword => 'Room password';

  @override
  String get roomEditPasswordKeep => 'Unchanged';

  @override
  String get roomEditSave => 'Save';

  @override
  String get roomEditSaved => 'Room settings saved';

  @override
  String get membersSearch => 'Search members';

  @override
  String get membersSearchClear => 'Clear search';

  @override
  String get membersStatusFilter => 'Show';

  @override
  String get membersOnline => 'Online';

  @override
  String get membersAll => 'All';

  @override
  String membersShowing(int count, int total) {
    return 'Showing $count of $total';
  }

  @override
  String get membersGroupOwners => 'Owners';

  @override
  String get membersGroupModerators => 'Moderators';

  @override
  String get membersGroupMembers => 'Members';

  @override
  String get membersEmpty => 'No members to show';

  @override
  String get membersLoadFailed => 'Couldn\'t load members.';

  @override
  String membersActions(String name) {
    return 'Actions: $name';
  }

  @override
  String get membersRoleOwner => 'Owner';

  @override
  String get membersRoleModerator => 'Moderator';

  @override
  String get membersRoleLeader => 'Leader';

  @override
  String get membersSetOwner => 'Set as owner';

  @override
  String get membersRemoveOwner => 'Remove as owner';

  @override
  String get membersSetLeader => 'Set as leader';

  @override
  String get membersRemoveLeader => 'Remove as leader';

  @override
  String get membersSetModerator => 'Set as moderator';

  @override
  String get membersRemoveModerator => 'Remove as moderator';

  @override
  String get membersIgnore => 'Ignore';

  @override
  String get membersUnignore => 'Unignore';

  @override
  String get membersMute => 'Mute';

  @override
  String get membersUnmute => 'Unmute';

  @override
  String get membersRemove => 'Remove from room';

  @override
  String get membersBan => 'Ban from room';

  @override
  String get membersMuteTitle => 'Mute user?';

  @override
  String membersMuteBody(String name) {
    return '$name won\'t be able to write in this room.';
  }

  @override
  String get membersRemoveTitle => 'Remove from room?';

  @override
  String membersRemoveBody(String name) {
    return '$name will be removed from the room.';
  }

  @override
  String get membersBanTitle => 'Ban from room?';

  @override
  String membersBanBody(String name) {
    return '$name will be removed from the room and won\'t be able to rejoin.';
  }

  @override
  String get membersAdd => 'Add';

  @override
  String get membersChooseUsers => 'Choose people';

  @override
  String get membersAddSelected => 'Add selected';

  @override
  String membersAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count people',
      one: 'Added $count person',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteLink => 'Invite link';

  @override
  String get membersInviteDays => 'Expires after';

  @override
  String membersInviteDaysValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteUses => 'Maximum uses';

  @override
  String membersInviteUsesValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uses',
      one: '$count use',
    );
    return '$_temp0';
  }

  @override
  String get membersInviteNoLimit => 'No limit';

  @override
  String get membersInviteGenerate => 'Generate new link';

  @override
  String get membersInviteCopy => 'Copy link';

  @override
  String get membersInviteCopied => 'Link copied';

  @override
  String get membersInviteForever => 'The link never expires.';

  @override
  String membersInviteExpires(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The link expires in $count days.',
      one: 'The link expires in $count day.',
    );
    return '$_temp0';
  }

  @override
  String get userInfoDirect => 'Message';

  @override
  String get userInfoMention => 'Mention';

  @override
  String get userInfoMore => 'More user actions';

  @override
  String get userInfoBlocked => 'Blocked';

  @override
  String get userInfoBio => 'Bio';

  @override
  String get userInfoNickname => 'Nickname';

  @override
  String get userInfoLocalTime => 'Local time';

  @override
  String get userInfoLoadFailed => 'Couldn\'t load user information.';

  @override
  String get userInfoBlock => 'Block';

  @override
  String get userInfoUnblock => 'Unblock';

  @override
  String get userInfoBlockTitle => 'Block user?';

  @override
  String userInfoBlockBody(String name) {
    return '$name won\'t be able to message you in this conversation.';
  }

  @override
  String get userInfoReport => 'Report';

  @override
  String userInfoReportTitle(String name) {
    return 'Report $name';
  }

  @override
  String get userInfoReportReason => 'Reason for the report';

  @override
  String get userInfoReported => 'Report sent';

  @override
  String get roomNotifyMute => 'Turn off notifications';

  @override
  String get roomNotifyMuteHint => 'No notifications from this room.';

  @override
  String get roomNotifyMuteGroup => 'Mute @all and @here';

  @override
  String get roomNotifyHideUnread => 'Hide unread counter';

  @override
  String get roomNotifyHideMentions => 'Hide mentions counter';

  @override
  String get roomNotifyDesktop => 'Desktop';

  @override
  String get roomNotifyMobile => 'Mobile';

  @override
  String get roomNotifyEmail => 'Email';

  @override
  String get roomNotifySound => 'Sound';

  @override
  String get roomNotifyPlaySound => 'Play sound';

  @override
  String get roomNotifyDefault => 'Default';

  @override
  String get roomNotifyAll => 'All messages';

  @override
  String get roomNotifyMentions => 'Mentions';

  @override
  String get roomNotifyNothing => 'Nothing';

  @override
  String get roomNotifySave => 'Save';

  @override
  String get roomNotifySaved => 'Notification settings saved';

  @override
  String get roomJoin => 'Join';

  @override
  String get roomJoinHint => 'You\'re not a member of this room.';

  @override
  String get roomJoinPassword => 'Room password';

  @override
  String get roomJoinWrongPassword => 'Wrong password';

  @override
  String get roomJoinNotAllowed => 'You can\'t join this room.';

  @override
  String get roomJoinNoPreview =>
      'Message preview is disabled. Join to see the messages.';

  @override
  String get roomJoinEmpty => 'There are no messages in this room yet.';

  @override
  String get roomJoinLoadOlder => 'Load older';

  @override
  String get roomJoinLoadFailed => 'Couldn\'t load the room preview.';

  @override
  String get createNew => 'Create new';

  @override
  String get createDirect => 'Direct message';

  @override
  String get createDiscussion => 'Discussion';

  @override
  String get createChannel => 'Channel';

  @override
  String get createTeam => 'Team';

  @override
  String get createChannelTitle => 'Create channel';

  @override
  String get createTeamTitle => 'Create team';

  @override
  String get createName => 'Name';

  @override
  String get createNameHint => 'No spaces or special characters.';

  @override
  String get createNameChecking => 'Checking…';

  @override
  String get createNameAvailable => 'Name available';

  @override
  String get createNameInvalid => 'The name contains invalid characters';

  @override
  String get createNameTaken => 'This name is taken';

  @override
  String get createTopic => 'Topic';

  @override
  String get createTopicHint => 'Shown in the room header';

  @override
  String get createMembers => 'Members';

  @override
  String get createMembersHint => 'Add people';

  @override
  String createMembersAdd(String name) {
    return 'Add $name';
  }

  @override
  String createMembersRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get createPrivate => 'Private';

  @override
  String get createPrivateHint => 'People can only join when invited.';

  @override
  String get createPublicHint => 'Anyone can find and join.';

  @override
  String get createAdvanced => 'Advanced settings';

  @override
  String get createReadOnly => 'Read-only';

  @override
  String get createReadOnlyHint => 'Only people with permission can write.';

  @override
  String get createBroadcast => 'Broadcast';

  @override
  String get createBroadcastHint =>
      'Only people with permission can write; replies go to direct messages.';

  @override
  String get createEncrypted => 'End-to-end encryption';

  @override
  String get createNotAllowed =>
      'You don\'t have permission to create this kind of room.';

  @override
  String get createSubmit => 'Create';

  @override
  String get createDiscussionTitle => 'Create discussion';

  @override
  String get createDiscussionHint =>
      'A discussion is a separate room linked to a channel, keeping the conversation apart.';

  @override
  String get createDiscussionParent => 'Parent room';

  @override
  String get createDiscussionParentHint => 'Search for a room';

  @override
  String get createDiscussionParentChange => 'Change parent room';

  @override
  String get createDiscussionName => 'Name';

  @override
  String get createDiscussionMessage => 'Message';

  @override
  String get createDiscussionMessageHint => 'First message (optional)';

  @override
  String get catalogTitle => 'Directory';

  @override
  String get catalogChannels => 'Channels';

  @override
  String get catalogUsers => 'Users';

  @override
  String get catalogTeams => 'Teams';

  @override
  String get catalogSearchHint => 'Search';

  @override
  String get catalogSearchClear => 'Clear search';

  @override
  String get catalogMyTeams => 'My teams';

  @override
  String get catalogMyTeamsEmpty => 'You are not a member of any team.';

  @override
  String get catalogEmpty => 'No results';

  @override
  String get catalogColName => 'Name';

  @override
  String get catalogColMembers => 'Members';

  @override
  String get catalogColChannels => 'Channels';

  @override
  String get catalogColCreated => 'Created';

  @override
  String get catalogColLastMessage => 'Last message';

  @override
  String get catalogColBelongsTo => 'Belongs to';

  @override
  String get catalogColUsername => 'Username';

  @override
  String get catalogColEmail => 'Email';

  @override
  String get catalogColJoined => 'Joined';

  @override
  String catalogSortBy(String column) {
    return 'Sort by $column';
  }

  @override
  String catalogSorted(String column, String direction) {
    return '$column, sorted $direction';
  }

  @override
  String get catalogAscending => 'ascending';

  @override
  String get catalogDescending => 'descending';

  @override
  String get loginForgotPassword => 'Forgot your password?';

  @override
  String get loginNewHere => 'New here?';

  @override
  String get loginCreateAccount => 'Create an account';

  @override
  String get loginOr => 'or';

  @override
  String externalLoginContinueWith(String service) {
    return 'Continue with $service';
  }

  @override
  String get externalLoginSaml => 'single sign-on (SAML)';

  @override
  String get externalLoginCas => 'CAS';

  @override
  String get externalLoginOtherMethod => 'Sign in with browser';

  @override
  String get externalLoginWaiting => 'Finish signing in in the browser window';

  @override
  String get externalLoginWaitingHint =>
      'You\'ll come back here automatically after signing in.';

  @override
  String get externalLoginAbort => 'Stop';

  @override
  String get externalLoginUnsupported =>
      'Sign-in with external services isn\'t available in the browser.';

  @override
  String get externalLoginServicesUnavailable =>
      'Couldn\'t load sign-in methods.';

  @override
  String get externalLoginBrowserUnavailable =>
      'Can\'t open the sign-in window.';

  @override
  String get externalLoginCancelled => 'Sign-in cancelled.';

  @override
  String get externalLoginInvalidCallback =>
      'The server returned an invalid response.';

  @override
  String get externalLoginHostMismatch =>
      'The response came from a different server and was rejected.';

  @override
  String get externalLoginRejected => 'The server rejected the sign-in.';

  @override
  String get externalLoginFailed => 'Sign-in failed.';

  @override
  String get externalLoginOtherAccount =>
      'The sign-in window returned an account that doesn\'t sign in with the selected service. Sign-in was stopped and that account\'s session was closed.';

  @override
  String get externalLoginCasUnavailable =>
      'This server also offers CAS sign-in, but the app can\'t complete it: the server hands the CAS session only to its own web page. Sign in with a password or another method.';

  @override
  String signedInAs(String name, String username, String host) {
    return 'Signed in as $name (@$username) on $host';
  }

  @override
  String signedInAsUsername(String username, String host) {
    return 'Signed in as @$username on $host';
  }

  @override
  String get usernameTitle => 'Choose a username';

  @override
  String get usernameHint =>
      'This account doesn\'t have a username yet. Choose one to finish signing in.';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameSave => 'Save and sign in';

  @override
  String get usernameSaving => 'Saving…';

  @override
  String get usernameEmpty => 'Enter a username.';

  @override
  String get usernameInvalid =>
      'The username contains invalid characters or is blocked.';

  @override
  String get usernameTaken => 'This username is taken.';

  @override
  String get usernameRejected =>
      'This username is taken or not allowed by the server.';

  @override
  String get registerTitle => 'Create an account';

  @override
  String get registerName => 'Name';

  @override
  String get registerEmail => 'Email';

  @override
  String get registerConfirmPassword => 'Confirm password';

  @override
  String get registerReason => 'Why do you want to join?';

  @override
  String get registerSubmit => 'Create account';

  @override
  String get registerSubmitting => 'Creating account…';

  @override
  String get registerBackToLogin => 'Back to sign in';

  @override
  String get registerHaveAccount => 'Already have an account?';

  @override
  String get registerDisabled => 'Registration is disabled.';

  @override
  String get registerSecretOnly =>
      'Accounts can only be created with a link from the administrator or an invitation.';

  @override
  String get registerLoadFailed => 'Couldn\'t load registration settings.';

  @override
  String get registerRequired => 'Required field.';

  @override
  String get registerUsernameInvalid =>
      'The username contains invalid characters.';

  @override
  String get registerUsernameTaken => 'This username is taken.';

  @override
  String get registerEmailInvalid => 'Invalid email address.';

  @override
  String get registerEmailTaken => 'This email is already in use.';

  @override
  String get registerEmailDomain => 'This domain isn\'t allowed.';

  @override
  String get registerNameInvalid => 'The name contains invalid characters.';

  @override
  String get registerPasswordsDontMatch => 'Passwords don\'t match.';

  @override
  String get registerPasswordPolicy =>
      'The password doesn\'t meet the server rules.';

  @override
  String get registerSecretInvalid => 'The registration link is invalid.';

  @override
  String get registerCustomFieldRejected =>
      'The server rejected the additional fields.';

  @override
  String registerCustomFieldRejectedField(String field) {
    return 'The server rejected the field “$field”.';
  }

  @override
  String registerCustomFieldRejectedReason(String reason) {
    return 'The server rejected the additional fields: $reason';
  }

  @override
  String get registerDisabledNow => 'Registration has just been disabled.';

  @override
  String get registerChooseOption => 'Choose one of the options.';

  @override
  String registerTooShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'At least $count characters.',
      one: 'At least $count character.',
    );
    return '$_temp0';
  }

  @override
  String registerTooLong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'At most $count characters.',
      one: 'At most $count character.',
    );
    return '$_temp0';
  }

  @override
  String get registerDoneTitle => 'Account created';

  @override
  String get registerAwaitingApproval =>
      'Your account is waiting for administrator approval. Sign in once it\'s approved.';

  @override
  String get registerVerifyEmail =>
      'Check your inbox and click the link in the email to verify your address. Then sign in.';

  @override
  String get registerSignInManually =>
      'Your account has been created. Sign in to continue.';

  @override
  String get passwordRulesTitle => 'The password must meet these rules:';

  @override
  String passwordRuleMinLength(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'at least $count characters',
      one: 'at least $count character',
    );
    return '$_temp0';
  }

  @override
  String passwordRuleMaxLength(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'at most $count characters',
      one: 'at most $count character',
    );
    return '$_temp0';
  }

  @override
  String passwordRuleRepeating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'at most $count repeated characters in a row',
      one: 'no repeated characters in a row',
    );
    return '$_temp0';
  }

  @override
  String get passwordRuleLowercase => 'a lowercase letter';

  @override
  String get passwordRuleUppercase => 'an uppercase letter';

  @override
  String get passwordRuleNumber => 'a number';

  @override
  String get passwordRuleSpecial => 'a special character';

  @override
  String passwordRuleMet(String rule) {
    return '$rule: met';
  }

  @override
  String passwordRuleUnmet(String rule) {
    return '$rule: not met';
  }

  @override
  String get resetTitle => 'Forgot your password?';

  @override
  String get resetBody =>
      'Enter the email address of your account. We\'ll send a link to set a new password.';

  @override
  String get resetSend => 'Send link';

  @override
  String get resetSending => 'Sending…';

  @override
  String get resetSent =>
      'If an account with this email exists, we\'ve sent a password reset link to it.';

  @override
  String get resetSendAgain => 'Send again';

  @override
  String get resetUnavailable => 'Password reset is disabled on this server.';

  @override
  String get inviteTitle => 'Invitation';

  @override
  String inviteForeignServer(String host) {
    return 'This invitation leads to $host, which isn\'t in the app. Check the invitation on this server?';
  }

  @override
  String get inviteCheck => 'Check invitation';

  @override
  String get inviteValidating => 'Checking the invitation…';

  @override
  String inviteValid(String host) {
    return 'The invitation to a room on $host is valid.';
  }

  @override
  String get inviteSignIn => 'Sign in and join';

  @override
  String get inviteRegister => 'Create an account and join';

  @override
  String get inviteJoin => 'Join';

  @override
  String get inviteJoining => 'Joining…';

  @override
  String inviteOtherAccount(String host, String current) {
    return 'This invitation is for $host, but you\'re signed in to $current. The app supports one account at a time: sign out to use it.';
  }

  @override
  String get inviteInvalid =>
      'This invitation is invalid, expired or already used.';

  @override
  String get inviteBanned =>
      'You\'re banned from this room, so you can\'t join it.';

  @override
  String get inviteFailed => 'Couldn\'t check the invitation.';

  @override
  String get inviteJoinFailed => 'Couldn\'t join the room.';

  @override
  String get linkConfirmServerTitle => 'Open a link from another server?';

  @override
  String get linkConfirmServerLead =>
      'This link points to a server that isn\'t in the app:';

  @override
  String get linkConfirmServerHint => 'Open it only if you trust this server.';

  @override
  String get linkConfirmLoginTitle => 'Sign in from a link?';

  @override
  String get linkConfirmLoginLead => 'This link will sign you in to:';

  @override
  String get linkConfirmLoginHint => 'Continue only if you opened it yourself.';

  @override
  String get linkServerKnown => 'This server is already in the app.';

  @override
  String get linkServerUnknown => 'This server isn\'t in the app.';

  @override
  String get linkOpen => 'Open';

  @override
  String get linkSignIn => 'Sign in';

  @override
  String get linkInvalid => 'Invalid link.';

  @override
  String linkWaitingForLogin(String host) {
    return 'Sign in to $host to open the link.';
  }

  @override
  String get linkRoomNotFound =>
      'You\'re not a member of this room or it doesn\'t exist.';

  @override
  String get linkOpenFailed => 'Couldn\'t open the link.';

  @override
  String serverSupportEnding(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Support for this server version ends in $days days.',
      one: 'Support for this server version ends in $days day.',
      zero: 'Support for this server version ends today.',
    );
    return '$_temp0';
  }

  @override
  String get serverSupportEndingSoon =>
      'Support for this server version ends soon.';

  @override
  String get serverSupportUnsupported =>
      'This server version is no longer supported. Ask your administrator to update it.';

  @override
  String get serverSupportLearnMore => 'Learn more';

  @override
  String get serverSupportDismiss => 'Dismiss warning';

  @override
  String get firstSyncFailedTitle => 'Couldn\'t load your account data';

  @override
  String firstSyncFailedBody(String host) {
    return 'Check the connection to $host and try again, or sign out.';
  }

  @override
  String get roomPanelTeamChannels => 'Team channels';

  @override
  String get teamChannelsSearch => 'Search channels';

  @override
  String get teamChannelsSearchClear => 'Clear search';

  @override
  String get teamChannelsFilter => 'Channel filter';

  @override
  String get teamChannelsAll => 'All';

  @override
  String get teamChannelsAutoJoin => 'Auto-join';

  @override
  String get teamChannelsAutoJoinTag => 'Auto-join';

  @override
  String teamChannelsShowing(int count, int total) {
    return 'Showing $count of $total';
  }

  @override
  String get teamChannelsEmpty => 'No channels on this team';

  @override
  String get teamChannelsLoadFailed => 'Could not load team channels';

  @override
  String get teamChannelsAddExisting => 'Add existing';

  @override
  String get teamChannelsCreate => 'Create new';

  @override
  String teamChannelsActions(String name) {
    return 'Actions for channel $name';
  }

  @override
  String get teamChannelPublic => 'public channel';

  @override
  String get teamChannelPrivate => 'private channel';

  @override
  String get teamChannelsRemove => 'Remove from team';

  @override
  String get teamChannelsRemoveTitle => 'Remove channel from team?';

  @override
  String teamChannelsRemoveBody(String name) {
    return 'Would you like to remove $name from this team? The channel will be moved back to the workspace.';
  }

  @override
  String get teamChannelsDelete => 'Delete channel';

  @override
  String get teamChannelsDeleteTitle => 'Delete channel?';

  @override
  String teamChannelsDeleteBody(String name) {
    return 'Channel $name and all its messages will be deleted. This cannot be undone.';
  }

  @override
  String teamChannelsRemoved(String name) {
    return '$name has been removed from the team';
  }

  @override
  String teamChannelsDeleted(String name) {
    return '$name has been deleted';
  }

  @override
  String teamChannelsAutoJoinOn(String name) {
    return 'New team members will join $name automatically';
  }

  @override
  String teamChannelsAutoJoinOff(String name) {
    return 'Auto-join disabled for $name';
  }

  @override
  String get teamChannelsAdded => 'Channels added';

  @override
  String get teamChannelsCreated => 'Channel created in the team';

  @override
  String get teamAddExistingTitle => 'Add existing channels';

  @override
  String get teamAddExistingLabel => 'Channels';

  @override
  String get teamAddExistingHint => 'Name of a channel you own';

  @override
  String get teamAddExistingNone => 'No matching channels';

  @override
  String get teamAddExistingAdd => 'Add';

  @override
  String teamAddExistingUnselect(String name) {
    return 'Remove $name from selection';
  }

  @override
  String get teamErrorLastOwner =>
      'You are the last owner of this team. Set another owner before leaving it.';

  @override
  String get teamErrorLastOwnerMember =>
      'This is the last owner of the team. Set another owner first.';

  @override
  String get teamErrorAlreadyInTeam => 'This channel is already on a team';

  @override
  String get teamErrorNoOwnerChannel =>
      'Only owners can add this channel to the team';

  @override
  String get teamErrorNotFound => 'This team no longer exists';

  @override
  String get teamErrorPrivate =>
      'This team is private and you are not a member';

  @override
  String teamParentLink(String name) {
    return 'Back to $name team';
  }

  @override
  String get roomInfoConvertToTeam => 'Convert to team';

  @override
  String get roomInfoConvertToTeamBody =>
      'You are converting this channel to a team. All members will be kept.';

  @override
  String get roomInfoConvertedToTeam => 'Room has been converted';

  @override
  String get roomInfoMoveToTeam => 'Move to team';

  @override
  String get roomInfoConvertToChannel => 'Convert to channel';

  @override
  String get teamConfirmTitle => 'Confirmation';

  @override
  String get teamContinue => 'Continue';

  @override
  String get teamBack => 'Back';

  @override
  String get teamYes => 'Yes';

  @override
  String get teamMoveTitle => 'Select a team';

  @override
  String get teamMoveDescription1 =>
      'Moving a channel inside a team means that this channel will be added in the team\'s context, however, all channel\'s members, which are not members of the respective team, will still have access to this channel, but will not be added as team\'s members.';

  @override
  String get teamMoveDescription2 =>
      'All channel\'s management will still be made by the owners of this channel.';

  @override
  String get teamMoveDescription3 =>
      'Team\'s members and even team\'s owners, if not a member of this channel, can not have access to the channel\'s content.';

  @override
  String get teamMoveDescription4 =>
      'Please notice that the team\'s owner will be able to remove members from the channel.';

  @override
  String get teamMoveTeamLabel => 'Team';

  @override
  String get teamMoveSearchHint => 'Team name';

  @override
  String get teamMoveNone => 'No matching teams';

  @override
  String teamMoveConfirmBody(String name) {
    return 'After reading the previous instructions about this behavior, do you want to move this channel to $name?';
  }

  @override
  String get teamMoved => 'Channel moved to the team';

  @override
  String get teamChannelName => 'Channel name';

  @override
  String get teamJoinedAt => 'Joined at';

  @override
  String get teamMembersCount => 'Members';

  @override
  String get teamSelectAll => 'Select all';

  @override
  String get teamChannelLastOwner =>
      'You are the last owner of this channel. Once you leave the team, the channel will be kept inside the team but you will be managing it from outside.';

  @override
  String get teamMemberLastOwner =>
      'This user is the last owner of this channel.';

  @override
  String get teamLeaveTitle => 'Leave team';

  @override
  String get teamLeaveChooseBody =>
      'Select the team channels you would like to leave.';

  @override
  String get teamLeaveConfirmBody => 'You are leaving this team.';

  @override
  String get teamLeave => 'Leave';

  @override
  String get teamLeft => 'Left the team successfully';

  @override
  String get teamConvertTitle => 'Converting team to channel';

  @override
  String get teamConvertChooseBody =>
      'Select the team\'s channels you would like to delete, the ones you do not select will be moved to the workspace. Notice that public channels will be public and visible to everyone.';

  @override
  String get teamConvertConfirmBody =>
      'You are converting this team to a channel.';

  @override
  String get teamConvert => 'Convert';

  @override
  String get teamConverted => 'Team converted to channel';

  @override
  String get teamDeleteChooseTitle => 'And about the channels?';

  @override
  String get teamDeleteChooseWarning => 'This can\'t be undone.';

  @override
  String get teamDeleteChooseBody =>
      'Once you delete a team, all chat content and configuration will be deleted. Select the channels you would like to delete. The ones you decide to keep will be available on your workspace. Notice that public channels will still be public and visible to everyone.';

  @override
  String teamDeleteConfirmBody(String name) {
    return 'Deleting team $name will also delete all its messages. This cannot be undone.';
  }

  @override
  String get teamDeletedChannels =>
      'The following channels are going to be deleted:';

  @override
  String get teamKeptChannels =>
      'The following channels will be moved to the workspace:';

  @override
  String get teamDeleteConfirm => 'Yes, delete';

  @override
  String get teamDeleted => 'Team has been deleted';

  @override
  String get teamChannelsLoading => 'Loading team channels…';

  @override
  String get memberRemoveFromTeam => 'Remove from team';

  @override
  String get teamRemoveMemberTitle => 'Removing member';

  @override
  String get teamRemoveMemberChooseBody =>
      'Select the channels you want the user to be removed from.';

  @override
  String teamRemoveMemberConfirmBody(String name) {
    return 'You are removing $name from this team.';
  }

  @override
  String get teamRemove => 'Remove';

  @override
  String get teamMemberRemoved => 'User has been removed from team';

  @override
  String get roomInviteTitle => 'Message request';

  @override
  String get roomInviteBody =>
      'You\'ve been invited to have a conversation with';

  @override
  String get roomInviteAccept => 'Accept';

  @override
  String get roomInviteReject => 'Reject';

  @override
  String get roomInviteRejectTitle => 'Reject invitation';

  @override
  String roomInviteRejectDmBody(String user) {
    return 'You\'re rejecting the invitation to join $user in a conversation. This cannot be undone.';
  }

  @override
  String roomInviteRejectRoomBody(String user, String room) {
    return 'You\'re rejecting the invitation from $user to join $room. This cannot be undone.';
  }

  @override
  String roomInviteFrom(String user) {
    return 'Invited by $user';
  }

  @override
  String get roomInvited => 'invitation';

  @override
  String get e2eeBannerSaveTitle => 'Save your new E2EE password';

  @override
  String get e2eeBannerSaveBody =>
      'Click here to view and save your new E2EE password.';

  @override
  String get e2eeBannerEnterTitle => 'Enter your E2E password';

  @override
  String get e2eeBannerEnterBody =>
      'Click here to enter your password and read encrypted messages.';

  @override
  String get e2eeBannerWrongBody =>
      'Your encryption password seems wrong. Click here to try again.';

  @override
  String get e2eeBannerError => 'Couldn\'t start end-to-end encryption.';

  @override
  String get e2eeBannerMemoryOnly =>
      'No system password store: encryption keys are kept in memory only. After a restart you\'ll need to enter your encryption password.';

  @override
  String get e2eeBannerDismiss => 'Dismiss';

  @override
  String get e2eeSaveTitle => 'Save your encryption password';

  @override
  String get e2eeSaveBody =>
      'Create secure private rooms and direct messages with end-to-end encryption. This password won\'t be stored on the server. You can use it on all your devices.';

  @override
  String get e2eeSaveOnce =>
      'Save it now somewhere safe: without it you can\'t read encrypted messages on other devices.';

  @override
  String get e2eeSavePasswordIs => 'Your E2EE password is:';

  @override
  String get e2eeSaveMemoryOnly =>
      'This device has no system password store. If you close the app before saving the password, it will be lost together with access to encrypted messages.';

  @override
  String get e2eeCopy => 'Copy password';

  @override
  String get e2eeCopied => 'Password copied to the clipboard';

  @override
  String get e2eeSaveLater => 'Do it later';

  @override
  String get e2eeSaveLaterHint =>
      'You can do this later from the account menu.';

  @override
  String get e2eeSaveConfirm => 'I saved my password';

  @override
  String get e2eeEnabledToast => 'E2E encryption enabled';

  @override
  String get e2eeEnterTitle => 'Enter your E2E password';

  @override
  String get e2eeEnterBody =>
      'To access your encrypted private rooms and direct messages, enter your encryption password. You need to enter it on every device you use, since the key is not stored on the server.';

  @override
  String get e2eePasswordLabel => 'Encryption password';

  @override
  String get e2eeUnlock => 'Unlock';

  @override
  String get e2eeForgotPassword => 'Forgot your password? Reset it';

  @override
  String get e2eeWrongPassword => 'Wrong encryption password';

  @override
  String get e2eeInvalidPassword =>
      'The password can\'t be empty or contain characters outside Latin-1 (such as “ą”).';

  @override
  String get e2eeNetworkError => 'Couldn\'t reach the server. Try again.';

  @override
  String get e2eeNotAllowed => 'This can\'t be done right now.';

  @override
  String get e2eeChangeTitle => 'Change E2EE password';

  @override
  String get e2eeChangeBody =>
      'The password to encode and decode messages is not saved on the server. Store it securely, as it will be required on other devices.';

  @override
  String get e2eeNewPassword => 'New E2EE password';

  @override
  String get e2eeConfirmPassword => 'Confirm new E2EE password';

  @override
  String get e2eePasswordsDiffer => 'Passwords do not match';

  @override
  String get e2eePasswordPolicy =>
      'The encryption password doesn\'t meet the requirements.';

  @override
  String get e2eeComposerNotReady =>
      'Encryption for this room isn\'t ready yet. Messages will wait and go out encrypted once the key arrives.';

  @override
  String get e2eeChangeSave => 'Save changes';

  @override
  String get e2eeChangeDone => 'Your encryption password was changed';

  @override
  String get e2eeResetTitle => 'Reset E2EE password';

  @override
  String get e2eeResetBody =>
      'Resetting will log you out everywhere and generate a new E2EE password when you log back in. You\'ll regain access to encrypted rooms with online members, but not to those without any members online.';

  @override
  String get e2eeResetWarning =>
      'Messages encrypted with your old keys may become unreadable for good.';

  @override
  String get e2eeResetConfirm => 'Reset';

  @override
  String get e2eeResetTwoFactor => 'Confirm the reset.';

  @override
  String get e2eeResetAccountPassword => 'Account password';

  @override
  String get e2eeResetInvalidCode => 'Wrong code or password. Try again.';

  @override
  String get e2eeMenuSection => 'End-to-end encryption';

  @override
  String get e2eeMenuRetry => 'Start encryption again';

  @override
  String get e2eeEncrypted => 'Encrypted';

  @override
  String e2eeRoomIsEncrypted(String room) {
    return '$room is encrypted';
  }

  @override
  String get e2eeRoomSaveToAccess =>
      'Save your end-to-end encryption password to access';

  @override
  String get e2eeRoomEnterToAccess =>
      'Enter your end-to-end encryption password to access';

  @override
  String get e2eeRoomCheckBack => 'Check back later';

  @override
  String e2eeRoomWaitingKeys(String room) {
    return '$room encryption keys need to be updated to give you access. Another room member needs to be online for this to happen.';
  }

  @override
  String get e2eeRoomRequestKey => 'Request the key again';

  @override
  String get e2eeRoomKeyRequested => 'Asked the room members for the key';

  @override
  String get e2eeEnable => 'Enable E2E encryption';

  @override
  String get e2eeDisable => 'Disable E2E encryption';

  @override
  String get e2eeEnableTitle => 'Enable encryption?';

  @override
  String get e2eeEnableBody =>
      'End-to-end encryption keeps the conversation private: only room members can read messages and files in this room. Earlier messages stay unencrypted.';

  @override
  String get e2eeEnableConfirm => 'Enable encryption';

  @override
  String get e2eeDisableTitle => 'Disable encryption?';

  @override
  String get e2eeDisableBody =>
      'Disabling encryption will compromise the privacy of this room: new messages and files will be sent unencrypted and the server will see them. Encryption can be re-enabled later.';

  @override
  String get e2eeDisableConfirm => 'Disable encryption';

  @override
  String e2eeEnabledForRoom(String room) {
    return 'End-to-end encryption enabled for $room';
  }

  @override
  String e2eeDisabledForRoom(String room) {
    return 'End-to-end encryption disabled for $room';
  }

  @override
  String get e2eeToggleFailed => 'Couldn\'t change the room\'s encryption.';

  @override
  String get e2eeEnforced => 'The server enforces encryption of private rooms.';

  @override
  String get e2eeResetRoomKeyHint =>
      'If no one is able to access the encrypted content you can reset encryption keys instead.';

  @override
  String get e2eeResetRoomKeyTitle => 'Reset encryption keys';

  @override
  String get e2eeResetRoomKeyDescription =>
      'Resetting encryption keys will keep encryption enabled but access to previously encrypted content may be lost.';

  @override
  String get e2eeResetRoomKeyButton => 'Reset room encryption keys';

  @override
  String get e2eeResetRoomKeyModalBody =>
      'Resetting encryption keys is only recommended if no room member has a valid key to regain access to the previously encrypted content. All members may lose access to previously encrypted content. Proceed with caution.';

  @override
  String get e2eeResetRoomKeyIrreversible => 'This action cannot be undone.';

  @override
  String get e2eeResetRoomKeyDone => 'Encryption keys reset';

  @override
  String get e2eeResetRoomKeyFailed => 'Encryption keys reset failed.';

  @override
  String get e2eMsgEncrypted => 'End-to-end encrypted';

  @override
  String get e2eMsgWaitingForKey => 'Waiting for the encryption key…';

  @override
  String get e2eMsgNotReady => 'End-to-end encryption is not ready';

  @override
  String get e2eMsgUnknownKey => 'Message encrypted with a key you don\'t have';

  @override
  String get e2eMsgCorrupted => 'Couldn\'t decrypt the message';

  @override
  String get e2eMsgUnsupported => 'Unsupported encryption';

  @override
  String get e2eBlockUnknownRoom => 'Will send encrypted once the room loads';

  @override
  String get e2eBlockNotReady => 'Will send once encryption is ready';

  @override
  String get e2eBlockWaitingForKey =>
      'Will send once the room\'s encryption key arrives';

  @override
  String get e2eBlockFilesDisabled =>
      'The server doesn\'t allow files in encrypted rooms';

  @override
  String get e2eBlockEncryptionDisabled =>
      'This room is no longer encrypted, so the message wasn\'t sent';

  @override
  String get e2eDiscard => 'Discard';

  @override
  String get e2eSendUnencrypted => 'Send unencrypted';

  @override
  String get e2eSendUnencryptedTitle => 'Send unencrypted?';

  @override
  String get e2eSendUnencryptedBody =>
      'This room is no longer encrypted. Messages written while it was encrypted will be sent in plain text and the server will see them.';

  @override
  String get e2eSendUnencryptedFailed =>
      'Couldn\'t send the messages unencrypted.';

  @override
  String e2eEditBlocked(String reason) {
    return 'This message can\'t be edited. $reason';
  }

  @override
  String get e2eEditUndecryptable =>
      'A message that couldn\'t be decrypted can\'t be edited';

  @override
  String get e2eReasonNotReady => 'End-to-end encryption isn\'t ready.';

  @override
  String get e2eReasonNoKey => 'The room encryption key is missing.';

  @override
  String get e2eReasonFiles =>
      'The server doesn\'t allow files in encrypted rooms.';

  @override
  String get e2eReasonDisabled =>
      'The room is no longer encrypted. Send its messages without encryption first.';

  @override
  String get e2eFileCorrupted => 'The file is corrupted or was tampered with';

  @override
  String get e2eFileUnavailable => 'The file can\'t be decrypted';

  @override
  String get e2eDiscussionFirstMessageDisabled =>
      'You can start sending end-to-end encrypted messages in this discussion after its creation.';

  @override
  String get e2eCreateEncryptedHint => 'Messages will be end-to-end encrypted';

  @override
  String get e2eCreateEnforced => 'Enforced by workspace security policy';

  @override
  String get logoutE2eeUnsaved =>
      'Your encryption password isn\'t saved yet. After logging out it will be lost and encrypted messages will become unreadable. Save it now:';

  @override
  String logoutUnsent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unsent messages will be removed from this device.',
      one: 'One unsent message will be removed from this device.',
    );
    return '$_temp0';
  }

  @override
  String logoutUploads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count files are still uploading or waiting for a retry and will be lost.',
      one: 'One file is still uploading or waiting for a retry and will be lost.',
    );
    return '$_temp0';
  }

  @override
  String get logoutDeviceHistory =>
      'The history copy on this device will be deleted too. It isn\'t on the server or on your other devices. To keep it, first save it to a file on the \"History on this device\" page.';

  @override
  String get logoutAnyway => 'Log out anyway';

  @override
  String get accountsBackToAccounts => 'Back to accounts';

  @override
  String get accountsAdd => 'Add account';

  @override
  String accountsMentions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mentions',
      one: '1 mention',
    );
    return '$_temp0';
  }

  @override
  String get accountsUnread => 'unread';

  @override
  String get accountsMuted => 'notifications muted';

  @override
  String get accountsOffline => 'offline';

  @override
  String get accountsExpired => 'session expired';

  @override
  String get accountsOpening => 'opening';

  @override
  String accountsSwitch(String server) {
    return 'Switch account, now $server';
  }

  @override
  String accountsMenuTitle(String server) {
    return 'Account $server';
  }

  @override
  String get accountsMute => 'Mute notifications';

  @override
  String get accountsUnmute => 'Unmute notifications';

  @override
  String get accountsTheme => 'Theme for this server';

  @override
  String get accountsThemeGlobal => 'Same as global';

  @override
  String get accountsMoveUp => 'Move up';

  @override
  String get accountsMoveDown => 'Move down';

  @override
  String get accountsLogout => 'Log out of this server';

  @override
  String accountsExpiredNotice(String server) {
    return 'Your session on $server has expired.';
  }

  @override
  String accountsKeysResetNotice(String server) {
    return 'The encryption keys on $server were reset and the server signed this account out.';
  }

  @override
  String get accountsSignInAgain => 'Sign in';

  @override
  String linkAddAccount(String host) {
    return 'Sign in to $host to open the link. The account will be added next to the current ones.';
  }

  @override
  String get roomDraft => 'Draft';

  @override
  String get roomDraftThread => 'Thread draft';

  @override
  String roomDraftPreview(String text) {
    return 'Draft: $text';
  }

  @override
  String get localSearchTitle => 'Search messages';

  @override
  String localSearchRoomListEntry(String text) {
    return 'Search messages: “$text”';
  }

  @override
  String get localSearchPlaceholder => 'Search all rooms';

  @override
  String get localSearchClear => 'Clear search';

  @override
  String get localSearchHint =>
      'Words in any order, also parts of words, and phrases in quotes. Case and accents don’t matter.';

  @override
  String localSearchRange(String date) {
    return 'This device has messages from $date. Older ones may be missing.';
  }

  @override
  String get localSearchRangeEmpty =>
      'There are no messages to search on this device yet.';

  @override
  String localSearchIndexing(int count) {
    return 'Preparing search: $count messages. Results may be incomplete.';
  }

  @override
  String get localSearchDownload => 'History on this device';

  @override
  String get localSearchStart => 'Type text or choose a filter.';

  @override
  String get localSearchEmpty => 'No results on this device.';

  @override
  String get localSearchFailed => 'Couldn’t search messages.';

  @override
  String get localSearchUnavailable =>
      'Search on this device is not available.';

  @override
  String localSearchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
      zero: 'No results',
    );
    return '$_temp0';
  }

  @override
  String localSearchFilterPerson(String name) {
    return 'Person: $name';
  }

  @override
  String get localSearchFilterPersonAny => 'anyone';

  @override
  String localSearchFilterRoom(String name) {
    return 'Room: $name';
  }

  @override
  String get localSearchFilterRoomAny => 'all';

  @override
  String localSearchFilterDate(String range) {
    return 'Date: $range';
  }

  @override
  String get localSearchDateAny => 'any time';

  @override
  String get localSearchDateWeek => 'last week';

  @override
  String get localSearchDateMonth => 'last month';

  @override
  String get localSearchDateYear => 'last year';

  @override
  String get localSearchDateOlder => 'older than a year';

  @override
  String get localSearchDateCustom => 'custom range…';

  @override
  String localSearchDateBetween(String from, String to) {
    return '$from – $to';
  }

  @override
  String get localSearchFilterFiles => 'Only with files';

  @override
  String get localSearchPickPerson => 'Choose a person';

  @override
  String get localSearchPickRoom => 'Choose a room';

  @override
  String get localSearchPickSearch => 'Search';

  @override
  String get localSearchPickEmpty => 'Nothing found.';

  @override
  String localSearchHitLabel(
    String author,
    String room,
    String date,
    String text,
  ) {
    return '$author in $room, $date: $text';
  }

  @override
  String get localSearchFromServer => 'From the server';

  @override
  String localSearchRoomRange(String date) {
    return 'Results from this device (since $date) first, then from the server.';
  }

  @override
  String get localSearchRoomEncrypted =>
      'This room is encrypted, so search covers only messages on this device.';

  @override
  String get localSearchRoomLeft =>
      'You left this room, so search covers only messages on this device.';

  @override
  String get localSearchOffline => 'Offline: results only from this device.';

  @override
  String get localSearchServerFailed => 'Couldn’t search the server.';

  @override
  String get localSearchAllRooms => 'Search all rooms';

  @override
  String get localSearchOpsTitle => 'Operators (Polish ones work too)';

  @override
  String get localSearchOpAuthorExample => 'from:anna';

  @override
  String get localSearchOpAuthor => 'messages by a person (also od:)';

  @override
  String get localSearchOpRoomExample => 'in:general';

  @override
  String get localSearchOpRoom => 'in a room (w:)';

  @override
  String get localSearchOpHasExample => 'has:file  has:link';

  @override
  String get localSearchOpHas => 'with a file or a link (ma:plik, ma:link)';

  @override
  String get localSearchOpDateExample => 'after:2026-12-01  before:today';

  @override
  String get localSearchOpDate => 'after or before a day (po:, przed:)';

  @override
  String get localSearchOpPinnedExample => 'is:pinned';

  @override
  String get localSearchOpPinned => 'pinned only (przypięte:)';

  @override
  String get localSearchOpExcludeExample => '-word';

  @override
  String get localSearchOpExclude => 'without this word or phrase';

  @override
  String get localSearchOpQuotedExample => 'from:\"Anna Nowak\"';

  @override
  String get localSearchOpQuoted => 'names with spaces in quotes';

  @override
  String localSearchMissingPerson(String name) {
    return 'There are no messages from “$name” on this device. Pick a person from the suggestions or the filter.';
  }

  @override
  String localSearchMissingRoom(String name) {
    return 'There’s no room “$name”. Pick a room from the suggestions or the filter.';
  }

  @override
  String get localSearchSuggestions => 'Suggestions';

  @override
  String localSearchDateFrom(String date) {
    return 'from $date';
  }

  @override
  String localSearchDateUntil(String date) {
    return 'until $date';
  }

  @override
  String get deviceHistoryTitle => 'History on this device';

  @override
  String get deviceHistoryKeep => 'Keep history on this device';

  @override
  String get deviceHistoryKeepBody =>
      'The app downloads messages from all rooms of the account on its own, including encrypted ones and thread replies, and covers rooms you join later. Messages the server deletes after the retention period stay here; messages deleted by hand disappear as before. Downloading only happens while the app is running, so open it now and then. The copy exists only here, not on the server or your other devices, and signing out deletes it.';

  @override
  String deviceHistoryPolicy(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'The server deletes messages older than $days days.',
      one: 'The server deletes messages older than $days day.',
    );
    return '$_temp0';
  }

  @override
  String get deviceHistoryNoPolicy =>
      'The server has no retention period turned on right now.';

  @override
  String get deviceHistoryDownload => 'Download full history';

  @override
  String get deviceHistoryDownloadBody =>
      'Downloads all messages available on the server in the background, including thread replies, and then keeps them in sync with the server, so you can search them offline. Nothing is marked as read.';

  @override
  String get deviceHistoryStart => 'Download';

  @override
  String get deviceHistoryPause => 'Pause';

  @override
  String get deviceHistoryResume => 'Resume';

  @override
  String get deviceHistoryCancel => 'Stop downloading';

  @override
  String deviceHistoryProgress(int done, int total, String messages) {
    return 'Rooms: $done of $total, messages downloaded: $messages.';
  }

  @override
  String get deviceHistoryPaused => 'Download paused.';

  @override
  String get deviceHistoryWaiting => 'Waiting for a connection to the server.';

  @override
  String get deviceHistoryDone =>
      'History downloaded. Downloaded rooms are kept in sync with the server.';

  @override
  String get deviceHistoryEnableTitle => 'Keep history on this device?';

  @override
  String get deviceHistoryEnableBody =>
      'Message content, including from encrypted rooms, will be stored on this device in a database without its own encryption. Anyone with access to this user’s files on the system can read it.';

  @override
  String get deviceHistoryEnableConfirm => 'Turn on';

  @override
  String get deviceHistoryAuto => 'History download';

  @override
  String get deviceHistoryWorking => 'Downloading.';

  @override
  String deviceHistoryUpToDate(String date) {
    return 'History up to date, checked $date.';
  }

  @override
  String get deviceHistoryNoRooms =>
      'This account has no rooms right now. History of rooms you join will be downloaded automatically.';

  @override
  String get deviceHistoryAllExcluded =>
      'All rooms are turned off in the list below, so no history is being downloaded. History of rooms you turn on there or join later will be downloaded automatically.';

  @override
  String get deviceHistoryRooms => 'Rooms';

  @override
  String get deviceHistoryRoomsBody =>
      'Turning a room off stops downloading its history. Messages already downloaded stay on this device.';

  @override
  String get deviceHistoryRoomsSearch => 'Search rooms';

  @override
  String get deviceHistoryRoomsEmpty => 'No rooms match.';

  @override
  String get deviceHistoryRoomsNone => 'This account has no rooms right now.';

  @override
  String get deviceHistoryRoomsMore => 'Show more';

  @override
  String get deviceHistoryRoomDone => 'Downloaded';

  @override
  String get deviceHistoryRoomPending => 'Waiting to download';

  @override
  String get deviceHistoryRoomExcluded => 'Off, downloaded messages stay';

  @override
  String get roomInfoKeepHistory => 'Keep this room’s history on this device';

  @override
  String get roomInfoKeepHistoryBody =>
      'Turning it off stops downloading. Messages already downloaded stay on this device.';

  @override
  String get deviceHistoryStorage => 'Space on this device';

  @override
  String deviceHistoryUsage(String messages, String archived, String size) {
    return 'Messages: $messages, including kept after the retention period or from rooms you left: $archived. Account data takes $size.';
  }

  @override
  String get deviceHistoryClear => 'Delete kept messages';

  @override
  String get deviceHistoryClearTitle => 'Delete kept messages?';

  @override
  String get deviceHistoryClearBody =>
      'Messages the server no longer has and the history of rooms you left will be removed from this device for good. They can’t be recovered.';

  @override
  String get deviceHistoryClearConfirm => 'Delete';

  @override
  String get deviceHistoryFiles => 'Files on this device';

  @override
  String get deviceHistoryFilesBody =>
      'Copies of message files open even when the server no longer has them. The app downloads them in the background, slowly and not over mobile data. Files from encrypted rooms stay encrypted on disk.';

  @override
  String get deviceHistoryFilesMode => 'File copies';

  @override
  String get deviceHistoryFilesOff => 'Off';

  @override
  String get deviceHistoryFilesImages => 'Images only';

  @override
  String get deviceHistoryFilesAll => 'All files';

  @override
  String get deviceHistoryFilesNeedsKeep =>
      'Copies are made while keeping messages is on.';

  @override
  String get deviceHistoryFilesLimit => 'Space for copies';

  @override
  String get deviceHistoryFilesLimitBody =>
      'When it is exceeded, copies from the oldest messages are removed.';

  @override
  String get deviceHistoryFilesFileLimit => 'Largest file';

  @override
  String get deviceHistoryFilesNoLimit => 'No limit';

  @override
  String deviceHistoryFilesUsage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file copies take $size.',
      one: '$count file copy takes $size.',
      zero: 'No file copies yet.',
    );
    return '$_temp0';
  }

  @override
  String get deviceHistoryFilesCopying => 'Copying files.';

  @override
  String get deviceHistoryFilesMetered =>
      'Waiting for a network without a data limit, such as Wi-Fi.';

  @override
  String get deviceHistoryFilesClear => 'Delete file copies';

  @override
  String get deviceHistoryFilesClearTitle => 'Delete file copies?';

  @override
  String get deviceHistoryFilesClearBody =>
      'The copies will be removed from this device and copying will be turned off. Files the server no longer has can no longer be opened.';

  @override
  String get deviceHistoryFilesWeb =>
      'In the browser the app does not keep file copies: it has no lasting place for files. Images already shown may stay in the browser cache until the browser clears it.';

  @override
  String get deviceHistoryTransfer => 'Move to another device';

  @override
  String get deviceHistoryTransferBody =>
      'Save the history from this device in a single file and restore it on another device after signing in to the same account on the same server. The file is always encrypted with a password you set. It contains no account passwords, tokens or encryption keys. Restoring does not change newer data and does not bring back messages deleted by hand.';

  @override
  String get deviceHistoryTransferExport => 'Save to file';

  @override
  String get deviceHistoryTransferRestore => 'Restore from file';

  @override
  String get deviceHistoryTransferExportTitle => 'Save history to a file';

  @override
  String get deviceHistoryTransferExportBody =>
      'The password protects the file. Without it the file cannot be read, and the app does not remember it.';

  @override
  String get deviceHistoryTransferPassword => 'File password';

  @override
  String get deviceHistoryTransferRepeat => 'Repeat password';

  @override
  String get deviceHistoryTransferTooShort =>
      'The password must have at least 8 characters.';

  @override
  String get deviceHistoryTransferMismatch => 'The passwords do not match.';

  @override
  String get deviceHistoryTransferFiles =>
      'Include file copies (files from encrypted rooms open only with the room key)';

  @override
  String get deviceHistoryTransferSave => 'Save';

  @override
  String get deviceHistoryTransferRestoreTitle => 'Restore history';

  @override
  String deviceHistoryTransferRestoreBody(String name) {
    return 'File: $name. Enter the password set when saving. The app checks the whole file first and only then adds the history.';
  }

  @override
  String get deviceHistoryTransferRestoreConfirm => 'Restore';

  @override
  String deviceHistoryTransferExporting(String count) {
    return 'Saving: $count messages…';
  }

  @override
  String deviceHistoryTransferChecking(int percent) {
    return 'Checking the file: $percent%.';
  }

  @override
  String deviceHistoryTransferRestoring(int percent) {
    return 'Restoring: $percent%.';
  }

  @override
  String deviceHistoryTransferExported(String count) {
    return 'File saved. Messages in the file: $count.';
  }

  @override
  String deviceHistoryTransferRestored(String messages, String files) {
    return 'Restored. New messages: $messages, file copies: $files.';
  }

  @override
  String deviceHistoryTransferExportedLocked(String count, String locked) {
    return 'File saved. Messages in the file: $count. Skipped file copies from left encrypted rooms: $locked. Without the room key another device could not open them.';
  }

  @override
  String deviceHistoryTransferRestoredSkipped(
    String messages,
    String files,
    String skipped,
  ) {
    return 'Restored. New messages: $messages, file copies: $files. Skipped file copies that do not fit the storage limits: $skipped.';
  }

  @override
  String deviceHistoryTransferRestoredLocked(String locked) {
    return 'Skipped file copies from left encrypted rooms: $locked. They could not be opened without the room key.';
  }

  @override
  String get deviceHistoryTransferLargeTitle => 'Large files in the archive';

  @override
  String deviceHistoryTransferLargeBody(
    String limit,
    String count,
    String size,
  ) {
    return 'File copies larger than the single-file limit on this device ($limit): $count, $size in total. Restore them despite the limit? The limit for all copies still applies.';
  }

  @override
  String get deviceHistoryTransferLargeRestore => 'Restore despite the limit';

  @override
  String get deviceHistoryTransferLargeSkip => 'Skip large files';

  @override
  String get deviceHistoryTransferNotArchive =>
      'This is not a history file. Nothing was changed.';

  @override
  String get deviceHistoryTransferUnsupported =>
      'The file comes from a newer version of the app. Update the app. Nothing was changed.';

  @override
  String get deviceHistoryTransferWrongPassword =>
      'Wrong password. Nothing was changed.';

  @override
  String get deviceHistoryTransferCorrupted =>
      'The file is damaged or incomplete. Nothing was changed.';

  @override
  String get deviceHistoryTransferOtherAccount =>
      'This is the history of another account or server. Nothing was changed.';

  @override
  String get deviceHistoryTransferExportFailed => 'Could not save the file.';

  @override
  String get deviceHistoryTransferRestoreFailed =>
      'Restoring was interrupted. Restore the same file again: whatever is already on the device will be skipped.';

  @override
  String get deviceHistoryWeb =>
      'The browser may delete this data on its own, for example when clearing site data or running out of space. Keep a lasting copy in the desktop or mobile app instead.';

  @override
  String get deviceHistoryFailed => 'Couldn’t make the change.';

  @override
  String get deviceHistoryLeft => 'Rooms you left';

  @override
  String get deviceHistoryLeftBody =>
      'A room’s history stays on this device after you leave it, until you delete it. It is no longer reconciled with the server, and it merges with the room’s history if you rejoin.';

  @override
  String deviceHistoryLeftRoom(String date, String count) {
    return 'Left on $date. Messages: $count.';
  }

  @override
  String deviceHistoryLeftRoomFromFile(String date, String count) {
    return 'Restored from a file, as of $date. You are not a member of this room now. Messages: $count.';
  }

  @override
  String leftRoomSuffix(String name) {
    return '$name (left)';
  }

  @override
  String leftRoomBanner(String date) {
    return 'History copy on this device. You left this room on $date.';
  }

  @override
  String leftRoomBannerFromFile(String date) {
    return 'History copy restored from a file, as of $date. You are not a member of this room now.';
  }

  @override
  String get leftRoomOpen => 'Open';

  @override
  String get leftRoomDelete => 'Delete history';

  @override
  String get leftRoomDeleteTitle => 'Delete room history?';

  @override
  String leftRoomDeleteBody(String name) {
    return 'Messages, threads and file copies of “$name” will be removed from this device for good. They can’t be recovered.';
  }

  @override
  String get leftRoomDeleteConfirm => 'Delete';

  @override
  String get leftRoomForget => 'Also delete the history from this device';

  @override
  String get leftRoomKept =>
      'This room’s history will stay on this device, under “History on this device”.';

  @override
  String get themeCustomNew => 'New theme';

  @override
  String get themeCustomImport => 'Import theme…';

  @override
  String get themeCustomEdit => 'Edit theme';

  @override
  String themeCustomCopyName(String name) {
    return '$name (copy)';
  }

  @override
  String get themeEditorTitle => 'Theme editor';

  @override
  String get themeEditorBack => 'Back to settings';

  @override
  String get themeEditorName => 'Theme name';

  @override
  String themeEditorNameInvalid(int max) {
    return 'The name must have 1 to $max characters.';
  }

  @override
  String themeEditorBase(String name) {
    return 'Based on: $name. Unchanged colors come from it.';
  }

  @override
  String get themeEditorUndo => 'Undo';

  @override
  String get themeEditorRedo => 'Redo';

  @override
  String themeEditorReset(String token) {
    return 'Restore value of $token';
  }

  @override
  String get themeEditorExport => 'Export…';

  @override
  String get themeEditorExported => 'Theme file saved.';

  @override
  String get themeEditorExportFailed => 'Couldn’t save the file.';

  @override
  String get themeEditorDelete => 'Delete theme';

  @override
  String themeEditorDeleteTitle(String name) {
    return 'Delete theme “$name”?';
  }

  @override
  String get themeEditorDeleteBody =>
      'The theme will be removed from this device for all accounts. A previously exported file stays.';

  @override
  String get themeEditorDeleteConfirm => 'Delete';

  @override
  String get themeEditorPreview => 'Preview';

  @override
  String get themeEditorContrastTitle => 'Low contrast after your changes';

  @override
  String themeEditorContrastPair(String pair, String ratio, String required) {
    return '$pair: $ratio:1, needs $required:1';
  }

  @override
  String themeEditorColor(String token, String value) {
    return '$token: $value';
  }

  @override
  String get themeEditorChanged => 'changed';

  @override
  String themeEditorPickTitle(String token) {
    return 'Color: $token';
  }

  @override
  String get themeEditorHue => 'Hue';

  @override
  String get themeEditorSaturation => 'Saturation';

  @override
  String get themeEditorBrightness => 'Brightness';

  @override
  String get themeEditorOpacity => 'Opacity';

  @override
  String get themeEditorHex => 'Color code';

  @override
  String get themeEditorHexHint => '#RRGGBB or #RRGGBBAA';

  @override
  String get themeEditorHexInvalid =>
      'Enter the color as #RRGGBB or #RRGGBBAA.';

  @override
  String get themeEditorApply => 'Apply';

  @override
  String get themeGroupSurface => 'Backgrounds';

  @override
  String get themeGroupStroke => 'Borders';

  @override
  String get themeGroupFont => 'Text';

  @override
  String get themeGroupStatus => 'Messages and statuses';

  @override
  String get themeGroupBadge => 'Badges';

  @override
  String get themeGroupPresence => 'Presence';

  @override
  String get themeGroupShadow => 'Shadows and focus';

  @override
  String get themeGroupButton => 'Buttons';

  @override
  String get themeGroupNav => 'Navigation';

  @override
  String get themeGroupCode => 'Code block';

  @override
  String get themeImportFailedTitle => 'Couldn’t import the theme';

  @override
  String themeImportTooLarge(int max) {
    return 'The file is too large: a theme has at most $max KB.';
  }

  @override
  String get themeImportNotJson => 'This isn’t a JSON file.';

  @override
  String get themeImportNotTheme => 'This isn’t a flutchat theme file.';

  @override
  String get themeImportNewer =>
      'The file comes from a newer app version. Update the app to open it.';

  @override
  String themeImportBadName(int max) {
    return 'The theme has no valid name (1 to $max characters).';
  }

  @override
  String themeImportBadBase(String base) {
    return 'Unknown base theme “$base”.';
  }

  @override
  String themeImportUnknownToken(String token) {
    return 'Unknown color “$token”. The file is damaged or comes from another app.';
  }

  @override
  String themeImportBadColor(String token) {
    return 'Invalid color “$token”: use #RRGGBB or #RRGGBBAA.';
  }

  @override
  String get themeImportReadFailed => 'Couldn’t read the file.';

  @override
  String themeImported(String name) {
    return 'Imported theme “$name”.';
  }

  @override
  String get themePreviewRoom => 'project';

  @override
  String get themePreviewFirst => 'Hi! Trying the new theme?';

  @override
  String get themePreviewSecond => 'Yes, code and links have their colors too:';

  @override
  String get themePreviewLink => 'documentation';

  @override
  String get themePreviewSend => 'Send';

  @override
  String get themePreviewMention => 'mention';

  @override
  String get appLockTitle => 'App locked';

  @override
  String get appLockEnterPin => 'Enter your PIN to unlock.';

  @override
  String get appLockPin => 'PIN';

  @override
  String get appLockUnlock => 'Unlock';

  @override
  String appLockPinLength(int length) {
    return 'The PIN has $length digits.';
  }

  @override
  String get appLockPinMismatch => 'The PINs do not match.';

  @override
  String get appLockCurrentPin => 'Current PIN';

  @override
  String appLockNewPin(int length) {
    return 'New PIN ($length digits)';
  }

  @override
  String get appLockRepeatPin => 'Repeat the PIN';

  @override
  String appLockPinHint(int length) {
    return 'The PIN has $length digits. Remember it: it cannot be recovered, and without it all accounts must be signed out.';
  }

  @override
  String get appLockSetPin => 'Set PIN';

  @override
  String get appLockSaveFailed =>
      'Could not save the PIN in the password store.';

  @override
  String get appLockBadPin => 'Wrong PIN.';

  @override
  String appLockWrongPin(int left) {
    String _temp0 = intl.Intl.pluralLogic(
      left,
      locale: localeName,
      other: 'Wrong PIN. $left more attempts before a pause.',
      one: 'Wrong PIN. One more attempt before a pause.',
    );
    return '$_temp0';
  }

  @override
  String appLockWaitSeconds(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Too many wrong attempts. Try again in $seconds seconds.',
      one: 'Too many wrong attempts. Try again in a second.',
    );
    return '$_temp0';
  }

  @override
  String appLockWaitMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Too many wrong attempts. Try again in $minutes minutes.',
      one: 'Too many wrong attempts. Try again in a minute.',
    );
    return '$_temp0';
  }

  @override
  String get appLockCorrupted =>
      'The lock record on this device is damaged, so the PIN cannot be checked.';

  @override
  String get appLockUnreadable =>
      'The PIN could not be read from the system password store. Content stays hidden. Unlock the password store (keyring) and try again.';

  @override
  String get appLockStillUnreadable =>
      'The password store still cannot be read.';

  @override
  String get appLockCounterUnsaved =>
      'The wrong attempt counter could not be saved, so the next attempt is allowed only after a pause.';

  @override
  String get appLockForgot => 'I forgot my PIN';

  @override
  String get appLockForgotTitle => 'Forgot your PIN?';

  @override
  String appLockForgotBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The PIN cannot be recovered. You can sign out all $count accounts on this device and set a new PIN after signing in again.',
      one: 'The PIN cannot be recovered. You can sign out the account on this device and set a new PIN after signing in again.',
      zero: 'The PIN cannot be recovered. You can remove the PIN and the app data from this device.',
    );
    return '$_temp0';
  }

  @override
  String get appLockForgotHistory =>
      'The local message history will be removed from this device, including messages the server no longer has (the kept archive), and file copies. This cannot be undone.';

  @override
  String get appLockForgotE2ee =>
      'The end-to-end encryption password of one of the accounts has not been saved. Without it you will not be able to read encrypted messages after signing in again.';

  @override
  String get appLockForgotServer => 'Messages on the server stay.';

  @override
  String appLockForgotConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sign out all accounts',
      one: 'Sign out the account',
      zero: 'Remove PIN',
    );
    return '$_temp0';
  }

  @override
  String get appLockLoggingOut => 'Signing out…';

  @override
  String get appLockForgotFailedTitle => 'Could not remove the session';

  @override
  String get appLockForgotFailed =>
      'The accounts are logged out, but a saved session could not be removed from the system password store. The PIN stays so that the account does not come back without a PIN after a restart. Unlock the password store (keyring) and try again.';

  @override
  String get appLockRequiredTitle => 'The server requires an app lock';

  @override
  String get appLockRequiredBody =>
      'The server administrator requires the app to be protected with a PIN. Set a PIN to continue.';

  @override
  String get appLockSection => 'App lock';

  @override
  String get appLockToggle => 'Lock with a PIN';

  @override
  String get appLockProtects =>
      'The PIN protects against someone who picks up this device while it is unlocked: it covers the app after start and after the chosen time, hides notification content and the app switcher preview. The PIN itself does not encrypt data: anyone with access to the files or a backup can read downloaded files without it, and the message history too unless the database is encrypted (below).';

  @override
  String get appLockUnavailable =>
      'The lock needs the system password store (in a browser: an https connection), which is not available here.';

  @override
  String get appLockForcedNote =>
      'Required by the server; it cannot be turned off.';

  @override
  String get appLockEnableTitle => 'Set a PIN';

  @override
  String get appLockChangePin => 'Change PIN';

  @override
  String get appLockLockNow => 'Lock now';

  @override
  String appLockShortcutHint(String shortcut) {
    return 'Lock shortcut: $shortcut';
  }

  @override
  String get appLockDisableTitle => 'Turn off the lock?';

  @override
  String get appLockDisable => 'Turn off';

  @override
  String get appLockTimeout => 'Lock';

  @override
  String get appLockTimeoutNow => 'Immediately after leaving the app';

  @override
  String appLockTimeoutMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'After $minutes minutes in the background or idle',
      one: 'After a minute in the background or idle',
    );
    return '$_temp0';
  }

  @override
  String appLockTimeoutHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'After $hours hours in the background or idle',
      one: 'After an hour in the background or idle',
    );
    return '$_temp0';
  }

  @override
  String appLockTimeoutSeconds(int seconds) {
    return 'After $seconds s in the background or idle';
  }

  @override
  String appLockTimeoutByServer(String label) {
    return '$label (required by the server)';
  }

  @override
  String get appLockBiometricToggle => 'Unlock with fingerprint or face';

  @override
  String get appLockBiometricHint =>
      'The PIN always remains a second way in. Any fingerprint or face saved in the system unlocks the app, including ones added later.';

  @override
  String get appLockBiometricUnavailable =>
      'Unlocking with a fingerprint or face needs a sensor and a fingerprint or face saved in the system settings.';

  @override
  String get appLockBiometricEnableTitle => 'Unlock with fingerprint or face';

  @override
  String get appLockBiometricEnableBody =>
      'Enter your PIN, then confirm with your fingerprint or face.';

  @override
  String get appLockBiometricEnable => 'Turn on';

  @override
  String get appLockBiometricReason => 'Unlock the app';

  @override
  String get appLockBiometricUnlock => 'Unlock with fingerprint or face';

  @override
  String get appLockBiometricLockedOut =>
      'Too many fingerprint or face attempts. Enter your PIN.';

  @override
  String get appLockBiometricFailed =>
      'Couldn\'t check your fingerprint or face. Enter your PIN.';

  @override
  String get appLockBiometricNotConfirmed =>
      'Unlocking with a fingerprint or face wasn\'t turned on because it wasn\'t confirmed.';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutVersion => 'Version';

  @override
  String get aboutServer => 'Server';

  @override
  String get aboutServerNone => 'None';

  @override
  String aboutServerVersion(String url, String version) {
    return '$url, Rocket.Chat $version';
  }

  @override
  String get aboutUnofficial =>
      'An unofficial Rocket.Chat client. This project is not affiliated with Rocket.Chat Technologies Corp.; the name Rocket.Chat only identifies the server the program works with.';

  @override
  String get aboutPackages => 'Package licenses';

  @override
  String get aboutResources => 'Resources bundled with the program';

  @override
  String get aboutResourcesHint =>
      'Fonts, icons, data and code with licenses that are not in the package list.';

  @override
  String get aboutTrademarks =>
      'DWG is a trademark of Autodesk, Inc. The program reads .dwg files with the independent cad_drawing_reader library and is not affiliated with Autodesk.';

  @override
  String get aboutShowLicense => 'License';

  @override
  String aboutShowLicenseOf(String name) {
    return 'License: $name';
  }

  @override
  String get shareTitle => 'Share';

  @override
  String get shareAccount => 'Account';

  @override
  String get shareMessage => 'Message';

  @override
  String get shareMessageHint => 'Message text';

  @override
  String get shareMessageOptionalHint => 'Message before the files (optional)';

  @override
  String get shareNext => 'Next';

  @override
  String get shareSent => 'Shared.';

  @override
  String shareFailed(String names) {
    return 'Could not share to: $names.';
  }

  @override
  String shareFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
      zero: 'No files',
    );
    return '$_temp0';
  }

  @override
  String get shareUnnamedFile => 'unnamed file';

  @override
  String shareSkippedForbidden(String name) {
    return '$name: skipped because the app that provided it did not share it safely.';
  }

  @override
  String shareSkippedTooLarge(String name, String size) {
    return '$name: too large to prepare for sending ($size).';
  }

  @override
  String shareSkippedUnreadable(String name) {
    return '$name: the file could not be read.';
  }

  @override
  String shareSkippedTooMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skipped $count files over the limit of 100 files at once.',
      one: 'Skipped 1 file over the limit of 100 files at once.',
    );
    return '$_temp0';
  }

  @override
  String get shareFilesMissing =>
      'The shared files are no longer on this device. Share them again.';

  @override
  String get shareNeedsAccount =>
      'Sign in to send what was shared from another app.';

  @override
  String get dbEncSection => 'Database encryption on this device';

  @override
  String get dbEncToggle => 'Encrypt the message database';

  @override
  String get dbEncCovers =>
      'Covers messages, drafts, the send queue and the search index of all accounts on this device (the key is kept in the system password store); downloaded files, their copies and the image cache are not encrypted.';

  @override
  String get dbEncNoSecretStore =>
      'Not available: the key would have to be kept in a system password store (for example GNOME Keyring or KWallet), and there is none here.';

  @override
  String get dbEncNoCipher =>
      'Not available: the database encryption library could not be loaded.';

  @override
  String dbEncEncrypting(String account, int percent) {
    return 'Encrypting the database of $account: $percent%';
  }

  @override
  String dbEncDecrypting(String account, int percent) {
    return 'Decrypting the database of $account: $percent%';
  }

  @override
  String get dbEncWorking =>
      'Meanwhile this account waits with reads and writes and nothing is lost; an interrupted change finishes after a restart.';

  @override
  String dbEncNotEncrypted(String account, String reason) {
    return 'The database of $account is not encrypted: $reason.';
  }

  @override
  String dbEncNotDecrypted(String account, String reason) {
    return 'The database of $account is still encrypted: $reason.';
  }

  @override
  String get dbEncReasonNoSpace =>
      'not enough disk space for a copy of the database';

  @override
  String get dbEncReasonKeyStore =>
      'the system password store did not save the key';

  @override
  String get dbEncReasonVerification =>
      'the copy of the database failed the check, so the old database was kept';

  @override
  String get dbEncReasonBusy =>
      'the database is busy, maybe because of a second copy of the app';

  @override
  String get dbEncReasonOther => 'unexpected write error';

  @override
  String get dbEncRetry => 'Try again';

  @override
  String get dbEncDisableTitle => 'Turn off database encryption?';

  @override
  String get dbEncDisableBody =>
      'The databases of all accounts will be stored on this device unencrypted, and their keys removed from the password store.';

  @override
  String get dbEncDisable => 'Turn off';

  @override
  String dbEncProblems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The databases of $count accounts cannot be opened right now.',
      one: 'The database of one account cannot be opened right now.',
    );
    return '$_temp0';
  }

  @override
  String get dbEncShowProblems => 'Show';

  @override
  String get dbKeyUnavailableTitle =>
      'The account database is unavailable right now';

  @override
  String dbKeyUnavailableBody(String account) {
    return 'The local history of $account is encrypted, and the system password store that holds the key is unavailable right now (for example a locked keyring). Nothing was deleted. Unlock the password store and try again.';
  }

  @override
  String get dbKeyLostTitle => 'The local history cannot be read';

  @override
  String dbKeyLostBody(String account) {
    return 'The key to the encrypted history of $account is missing from the system password store or does not match (for example after the store was cleared or a backup was restored). The local history of this account cannot be read. Messages on the server are still there.';
  }

  @override
  String get dbKeyRetry => 'Try again';

  @override
  String get dbKeyStillFailing =>
      'The database of this account still cannot be opened.';

  @override
  String get dbKeyLater => 'Not now';

  @override
  String get dbKeyStartOver => 'Start over';

  @override
  String dbKeyStartOverConfirm(String account) {
    return 'The unreadable local history of $account will be removed from this device, together with archived messages the server no longer has, unsent messages and drafts. The account will download its history from the server again. This cannot be undone.';
  }

  @override
  String get dbKeyStartOverAction => 'Remove and start over';

  @override
  String get dbKeyCancel => 'Cancel';

  @override
  String get previewPdfOpening => 'Opening document…';

  @override
  String get previewPdfFailed =>
      'This PDF document can\'t be opened: it may be damaged. Save it or open it in another app.';

  @override
  String get previewPdfPasswordTitle => 'This document is password protected.';

  @override
  String get previewPdfPassword => 'Document password';

  @override
  String get previewPdfPasswordWrong => 'Wrong password. Try again.';

  @override
  String get previewPdfPasswordOpen => 'Open';

  @override
  String get previewPdfLocked =>
      'The document stays locked without its password.';

  @override
  String get previewPdfEnterPassword => 'Enter password';

  @override
  String get previewPdfZoomIn => 'Zoom in';

  @override
  String get previewPdfZoomOut => 'Zoom out';

  @override
  String get previewPdfFitWidth => 'Fit to width';

  @override
  String previewPdfZoom(int percent) {
    return '$percent%';
  }

  @override
  String previewPdfZoomLabel(int percent) {
    return 'Zoom $percent%';
  }

  @override
  String get previewPdfPage => 'Page number';

  @override
  String previewPdfPageOf(int count) {
    return 'of $count';
  }

  @override
  String previewPdfPageStatus(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String get previewPdfOutline => 'Contents';

  @override
  String get previewPdfSearching => 'Searching…';

  @override
  String get previewPdfLinkTitle => 'Open link from the document?';

  @override
  String previewPdfLinkBody(String url) {
    return 'The link leads to: $url';
  }

  @override
  String get previewPdfLinkOpen => 'Open';

  @override
  String get tableView => 'Table';

  @override
  String get tablePreparing => 'Preparing the table…';

  @override
  String get tableSeparator => 'Separator';

  @override
  String tableSeparatorValue(String name) {
    return 'Separator: $name';
  }

  @override
  String get tableSeparatorComma => 'comma';

  @override
  String get tableSeparatorSemicolon => 'semicolon';

  @override
  String get tableSeparatorTab => 'tab';

  @override
  String get tableSeparatorPipe => 'vertical bar';

  @override
  String tableSize(int rows, int columns) {
    return 'Rows: $rows, columns: $columns';
  }

  @override
  String get tableSheets => 'Sheets';

  @override
  String tableSheetHidden(String name) {
    return '$name (hidden)';
  }

  @override
  String tableGrid(String name) {
    return 'Sheet $name';
  }

  @override
  String tableCell(String address, String text) {
    return '$address: $text';
  }

  @override
  String tableCellEmpty(String address) {
    return '$address: empty';
  }

  @override
  String tableRange(String range, String cell) {
    return 'Selected $range. $cell';
  }

  @override
  String get tableCopy => 'Copy selected cells';

  @override
  String get tableCopied => 'Selected cells copied.';

  @override
  String get tableCopyTooLarge => 'The selection is too large to copy.';

  @override
  String tableOpenLink(String url) {
    return 'Open link $url';
  }

  @override
  String tableTruncated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The sheet is too large: only the first $count rows are shown.',
      one: 'The sheet is too large: only the first row is shown.',
    );
    return '$_temp0';
  }

  @override
  String get tableLegacyFormat =>
      'This is the old Excel format (xls), which the preview does not show. Save the file or open it in another app.';

  @override
  String get tableEncrypted =>
      'The file is password protected, so the preview cannot show it. Save it or open it in another app.';

  @override
  String get tableCorrupted =>
      'This spreadsheet cannot be read: the file may be damaged. Save it or open it in another app.';

  @override
  String get tableTooLarge =>
      'The spreadsheet is too large for the preview once unpacked. Save it or open it in another app.';

  @override
  String get tableEmpty => 'The sheet is empty.';

  @override
  String get documentPreparing => 'Preparing the document…';

  @override
  String get documentLayoutNote =>
      'The preview shows the content without the page layout. For the exact look, use “Open in another app”.';

  @override
  String get documentLayoutNoteWeb =>
      'The preview shows the content without the page layout. For the exact look, save the file and open it in another app.';

  @override
  String get documentCorrupted =>
      'This document cannot be read: the file may be damaged or in a different format. Save it or open it in another app.';

  @override
  String get documentEncrypted =>
      'The document is password protected, so the preview cannot show it. Save it or open it in another app.';

  @override
  String get documentLegacyFormat =>
      'This is the old Word format (doc), which the preview does not show. Save the file or open it in another app.';

  @override
  String get documentDrm =>
      'This book is copy protected (DRM), so the preview cannot show it. Open it in a reader that has access to it.';

  @override
  String get documentTooLarge =>
      'The document is too large for the preview once unpacked. Save it or open it in another app.';

  @override
  String get documentEmpty => 'The document has no content to show.';

  @override
  String get documentNoticeTrackedDeletions =>
      'The document has tracked changes: inserted text is shown, deleted text is left out.';

  @override
  String get documentNoticeUnsupportedImages =>
      'Some images (such as WMF or EMF) are not shown in the preview.';

  @override
  String get documentNoticeExternalImages =>
      'Images from the internet are not downloaded: only their addresses are shown.';

  @override
  String get documentNoticeTruncated =>
      'The document is too large: only its beginning is shown.';

  @override
  String get documentNoticeEquations => 'Equations are shown as plain text.';

  @override
  String get documentNoticeMacros =>
      'The document contains macros. The preview does not run them.';

  @override
  String get documentNoticeImagesOmitted =>
      'The document has too many images: some are left out.';

  @override
  String get documentOutline => 'Contents';

  @override
  String get documentZoomIn => 'Larger text';

  @override
  String get documentZoomOut => 'Smaller text';

  @override
  String documentZoom(int percent) {
    return '$percent%';
  }

  @override
  String documentZoomLabel(int percent) {
    return 'Text size $percent%';
  }

  @override
  String get documentCopied => 'Copied all text.';

  @override
  String get documentCopyTooLarge => 'The text is too long to copy in full.';

  @override
  String get documentContent => 'Document content';

  @override
  String get documentNotes => 'Notes';

  @override
  String documentTable(int rows, int columns) {
    return 'Table: $rows rows, $columns columns';
  }

  @override
  String get documentImage => 'Image';

  @override
  String documentImageExternal(String url) {
    return 'Image from $url (not downloaded)';
  }

  @override
  String documentImageUnsupported(String format) {
    return 'Image in the $format format, which the preview does not show';
  }

  @override
  String get documentImageTooLarge => 'The image is too large for the preview';

  @override
  String get documentImageMissing => 'The image is missing from the file';

  @override
  String get presentationPreparing => 'Preparing the presentation…';

  @override
  String get presentationLayoutNote =>
      'The preview shows the slide content in order, without the layout, animations or transitions. For the exact look, use “Open in another app”.';

  @override
  String get presentationLayoutNoteWeb =>
      'The preview shows the slide content in order, without the layout, animations or transitions. For the exact look, save the file and open it in another app.';

  @override
  String get presentationCorrupted =>
      'This presentation cannot be read: the file may be damaged or in a different format. Save it or open it in another app.';

  @override
  String get presentationEncrypted =>
      'The presentation is password protected, so the preview cannot show it. Save it or open it in another app.';

  @override
  String get presentationLegacyFormat =>
      'This is the old PowerPoint format (ppt), which the preview does not show. Save the file or open it in another app.';

  @override
  String get presentationTooLarge =>
      'The presentation is too large for the preview once unpacked. Save it or open it in another app.';

  @override
  String get presentationEmpty => 'The presentation has no slides.';

  @override
  String get presentationNoticeTruncated =>
      'The presentation is too large: only its beginning is shown.';

  @override
  String get presentationNoticeMacros =>
      'The presentation contains macros. The preview does not run them.';

  @override
  String get presentationContent => 'Presentation content';

  @override
  String get presentationOutline => 'Slides';

  @override
  String presentationOutlineEntry(int number, String title) {
    return '$number. $title';
  }

  @override
  String presentationOutlineUntitled(int number) {
    return 'Slide $number';
  }

  @override
  String get presentationPreviousSlide => 'Previous slide';

  @override
  String get presentationNextSlide => 'Next slide';

  @override
  String presentationPosition(int number, int total) {
    return '$number / $total';
  }

  @override
  String presentationSlideOf(int number, int total) {
    return 'Slide $number of $total';
  }

  @override
  String get presentationSlideHidden => 'Hidden';

  @override
  String presentationSlideHiddenLabel(String label) {
    return '$label, hidden slide';
  }

  @override
  String get presentationSpeakerNotes => 'Speaker notes';

  @override
  String get presentationChart => 'Chart';

  @override
  String presentationChartTitled(String title) {
    return 'Chart: $title';
  }

  @override
  String presentationChartNoData(String title) {
    return 'Chart “$title”: the chart data is not in the file, so the preview cannot show it.';
  }

  @override
  String get presentationChartNoDataUntitled =>
      'Chart: the chart data is not in the file, so the preview cannot show it.';

  @override
  String presentationEmbedded(String title) {
    return 'Embedded object “$title”, which the preview does not show.';
  }

  @override
  String get presentationEmbeddedUntitled =>
      'Embedded object, which the preview does not show.';

  @override
  String presentationMedia(String title) {
    return 'Video or audio “$title”: the preview does not play it.';
  }

  @override
  String get presentationMediaUntitled =>
      'Video or audio: the preview does not play it.';

  @override
  String get archivePreparing => 'Reading the archive contents…';

  @override
  String get archiveListOnly =>
      'The preview only lists the contents and extracts nothing. To open a file from inside, use “Open in another app”.';

  @override
  String get archiveListOnlyWeb =>
      'The preview only lists the contents and extracts nothing. To open a file from inside, save the archive and open it in another app.';

  @override
  String get archiveCorrupted =>
      'This archive cannot be read: the file may be damaged or in a different format. Save it or open it in another app.';

  @override
  String get archiveMultipart =>
      'This is one part of an archive split into several files. Its contents can only be listed by opening the whole archive in another app.';

  @override
  String get archiveEmpty => 'The archive is empty.';

  @override
  String get archiveContent => 'Archive contents';

  @override
  String get archiveExpandAll => 'Expand all folders';

  @override
  String get archiveCollapseAll => 'Collapse all folders';

  @override
  String archiveFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String archiveFolders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString folders',
      one: '1 folder',
    );
    return '$_temp0';
  }

  @override
  String archiveSummary(String files, String folders, String size) {
    return '$files, $folders, $size in total';
  }

  @override
  String archiveNoticeTooMany(int limit) {
    final intl.NumberFormat limitNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String limitString = limitNumberFormat.format(limit);

    return 'The archive has more entries than the preview shows: only the first $limitString are listed.';
  }

  @override
  String archiveNoticeTooManyOf(int total, int limit) {
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);
    final intl.NumberFormat limitNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String limitString = limitNumberFormat.format(limit);

    return 'The archive has $totalString entries: only the first $limitString are listed.';
  }

  @override
  String get archiveNoticeTruncated =>
      'The archive is cut short or damaged: the list ends where the damage begins.';

  @override
  String get archiveNoticeUnpackLimit =>
      'The archive is too large for the preview once unpacked: only the beginning is listed.';

  @override
  String get archiveNoticeEncrypted =>
      'Some files are password protected (marked with a lock).';

  @override
  String get archiveNoticeUnsafe =>
      'Some names are suspicious (such as “..”, a path from the drive root, or control or text direction characters). They are shown literally and marked.';

  @override
  String get archiveNoticeGzSize =>
      'The size stored in the gz file may be too small: unpacked, the file is probably over 4 GB.';

  @override
  String get archiveFolderLabel => 'folder';

  @override
  String get archiveEncrypted => 'encrypted';

  @override
  String get archiveUnsafeName => 'suspicious name';

  @override
  String get archiveLink => 'link';

  @override
  String get archiveSpecial => 'special file';

  @override
  String get dialogOpenFile => 'Choose a file';

  @override
  String get dialogSaveFile => 'Save as';

  @override
  String archiveLevel(int level) {
    return 'level $level';
  }
}
