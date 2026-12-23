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
  String get roomsGroupOther => 'Other';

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
  String get logout => 'Sign out';

  @override
  String get logoutConfirmTitle => 'Sign out?';

  @override
  String get logoutConfirmBody =>
      'The account data will be removed from this device.';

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
  String get messageTileAddReaction => 'Add reaction';

  @override
  String get messageTileQuote => 'Quote';

  @override
  String get messageTileReplyInThread => 'Reply in thread';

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
  String get contentDownloadFailed => 'Couldn\'t download the file.';

  @override
  String get contentImageFailed => 'Couldn\'t load the image.';

  @override
  String get contentImageRetry => 'Reload';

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
  String get externalLoginOtherMethod => 'Other sign-in method in browser';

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
  String linkConfirmServerBody(String host) {
    return 'This link points to $host, which isn\'t in the app. Open it only if you trust this server.';
  }

  @override
  String get linkConfirmLoginTitle => 'Sign in from a link?';

  @override
  String linkConfirmLoginBody(String host) {
    return 'This link will sign you in to $host. Continue only if you opened it yourself.';
  }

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
  String linkOtherServer(String host, String current) {
    return 'This link points to $host, but you\'re signed in to $current. The app supports one account at a time: sign out and sign in to $host to open it.';
  }

  @override
  String linkLoginWhileSignedIn(String host) {
    return 'Sign-in link for $host ignored: you\'re already signed in. Sign out first.';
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
}
