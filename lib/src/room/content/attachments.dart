import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/image_preview.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/room/content/collapsible.dart';
import 'package:flutchat/src/room/content/content_body.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/uikit_content.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/media_auto_download_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Cytaty w cytatach pokazujemy do tej głębokości (serwer i tak ogranicza łańcuch).
const _maxDepth = 3;

/// Załączniki wiadomości w kolejności serwera; null, gdy żaden nie ma czego pokazać.
///
/// Pliki usunięte przez serwer po terminie, których kopie są na urządzeniu (ARC-03), są
/// pokazane jak przed usunięciem.
Widget? messageAttachments(Message message, ContentEnv env) {
  final attachments =
      keptAttachments(message, env.media.kept, env.media.urls) ??
      message.attachments;
  final shown = attachments.where(_hasContent).toList();
  if (shown.isEmpty) return null;
  return AttachmentList(attachments: shown, env: env);
}

String? _nonEmpty(String? text) =>
    text == null || text.trim().isEmpty ? null : text;

/// Załącznik pliku (`type: file`): obraz, dźwięk, wideo albo inny plik.
bool _isFile(Attachment a) => a.type == 'file';

String? _fileLink(Attachment a) =>
    _nonEmpty(a.titleLink) ??
    _nonEmpty(a.imageUrl) ??
    _nonEmpty(a.audioUrl) ??
    _nonEmpty(a.videoUrl);

/// Stary załącznik z przyciskami (`actions`): pokazuje tylko je, jak `ActionAttachment` web.
bool _hasActions(Attachment a) =>
    !_isFile(a) && !a.isQuote && parseAttachmentActions(a.actions).isNotEmpty;

bool _hasContent(Attachment a) => _isFile(a)
    ? _fileLink(a) != null
    : _hasActions(a) ||
          a.isQuote ||
          a.fields.isNotEmpty ||
          [
            a.title,
            a.text,
            a.authorName,
            a.imageUrl,
            a.description,
          ].any((text) => _nonEmpty(text) != null);

/// Lista załączników; [depth] to poziom zagnieżdżenia w cytatach.
class AttachmentList extends StatelessWidget {
  const AttachmentList({
    required this.attachments,
    required this.env,
    this.depth = 0,
    super.key,
  });

  final List<Attachment> attachments;
  final ContentEnv env;
  final int depth;

  GalleryImage? _gallery(Attachment a) {
    final image = AttachmentImage.of(a);
    if (image == null) return null;
    final media = env.media;
    final thumb = attachmentImageOf(media, a, image.link);
    final link = _nonEmpty(a.titleLink);
    return GalleryImage(
      title: _nonEmpty(a.title) ?? _nonEmpty(a.imageAlt) ?? image.link,
      image: image,
      thumb: thumb,
      full: link == null ? thumb : attachmentImageOf(media, a, link),
      link: link ?? image.link,
      mimeType: a.imageType,
      secret: attachmentSecretLoader(a),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final images = [
      for (final a in attachments)
        if (_isFile(a)) ?_gallery(a),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: [
        for (final a in attachments)
          if (_hasActions(a))
            AttachmentActionsView(attachment: a, env: env)
          else if (a.isQuote)
            _Quote(attachment: a, env: env, depth: depth)
          else if (_isFile(a))
            switch (_gallery(a)) {
              final image? => _ImageAttachment(
                attachment: a,
                image: image,
                gallery: images,
                env: env,
              ),
              null when _mediaLink(a) != null && MessageMediaPlayer.available =>
                _MediaAttachment(attachment: a, env: env),
              null => _FileAttachment(attachment: a, env: env),
            }
          else
            _Generic(attachment: a, env: env, depth: depth),
      ],
    );
  }
}

/// Opis pliku nad nim (`descriptionMd` albo tekst).
Widget? _description(Attachment a, ContentEnv env) =>
    a.descriptionMd == null && _nonEmpty(a.description) == null
    ? null
    : ContentBody(
        blocks: env.account.markdown.content(a.descriptionMd, a.description),
        env: env,
      );

bool _collapsedByDefault(ContentEnv env) =>
    env.session.me.preferences['collapseMediaByDefault'] == true;

/// Czy pobrać plik [kind] o rozmiarze [size] bez dotknięcia (MED-11).
bool _autoDownload(
  BuildContext context,
  ContentEnv env,
  MediaKind kind,
  int? size,
) => MediaAutoDownloadScope.allows(
  context,
  kind: kind,
  preferences: env.account.preferences.preferences,
  size: size,
);

class _ImageAttachment extends StatefulWidget {
  const _ImageAttachment({
    required this.attachment,
    required this.image,
    required this.gallery,
    required this.env,
  });

  final Attachment attachment;
  final GalleryImage image;

  /// Obrazy tej wiadomości, między którymi chodzi podgląd pełnoekranowy.
  final List<GalleryImage> gallery;
  final ContentEnv env;

  @override
  State<_ImageAttachment> createState() => _ImageAttachmentState();
}

class _ImageAttachmentState extends State<_ImageAttachment> {
  late FileDownload _download = _create();

  FileDownload _create() => FileDownload.of(
    widget.env.media,
    widget.image.link!,
    fileName: widget.image.title,
    mimeType: widget.image.mimeType,
    secret: widget.image.secret,
    secretJson: attachmentSecretJson(widget.attachment),
  );

  @override
  void didUpdateWidget(_ImageAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.link != widget.image.link ||
        oldWidget.env.media != widget.env.media) {
      _download = _create();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final a = widget.attachment;
    final image = widget.image;
    final description = _description(a, widget.env);
    final index = widget.gallery.indexWhere(
      (g) => g.image.link == image.image.link,
    );
    final size = a.imageSize ?? a.size;
    final box = AttachmentImageBox(
      image: image,
      autoLoad: _autoDownload(context, widget.env, MediaKind.image, size),
      size: size,
      label: l10n.a11yAttachmentNamed(
        l10n.a11yImage,
        _nonEmpty(a.imageAlt) ?? image.title,
      ),
      onOpen: () => showImageViewer(
        context,
        images: widget.gallery,
        index: index < 0 ? 0 : index,
        media: widget.env.media,
        roomImages: widget.env.actions.roomImages,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?description,
        ListenableBuilder(
          listenable: _download,
          builder: (context, _) => ContentCollapsible(
            title: image.title,
            details:
                downloadStatusText(l10n, _download) ??
                _nonEmpty(
                  fileDetailsText(l10n.localeName, size: a.imageSize ?? a.size),
                ),
            initiallyCollapsed: a.collapsed || _collapsedByDefault(widget.env),
            trailing: [
              DownloadButton(download: _download, size: RcIconButtonSize.small),
            ],
            child: box,
          ),
        ),
      ],
    );
  }
}

/// Dźwięk albo wideo do odtworzenia w wiadomości (`audio_url`, `video_url`).
String? _mediaLink(Attachment a) =>
    _nonEmpty(a.audioUrl) ?? _nonEmpty(a.videoUrl);

/// Dźwięk albo wideo: tytuł z rozmiarem i pobieraniem, pod nim odtwarzacz.
class _MediaAttachment extends StatefulWidget {
  const _MediaAttachment({required this.attachment, required this.env});

  final Attachment attachment;
  final ContentEnv env;

  @override
  State<_MediaAttachment> createState() => _MediaAttachmentState();
}

class _MediaAttachmentState extends State<_MediaAttachment> {
  late FileDownload _download = _create();

  String get _link => _mediaLink(widget.attachment)!;

  String get _title =>
      _nonEmpty(widget.attachment.title) ??
      Uri.tryParse(_link)?.pathSegments.lastOrNull ??
      _link;

  FileDownload _create() => FileDownload.of(
    widget.env.media,
    _nonEmpty(widget.attachment.titleLink) ?? _link,
    fileName: _title,
    mimeType: widget.attachment.audioType ?? widget.attachment.videoType,
    secret: attachmentSecretLoader(widget.attachment),
    secretJson: attachmentSecretJson(widget.attachment),
  );

  @override
  void didUpdateWidget(_MediaAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_mediaLink(oldWidget.attachment) != _link ||
        oldWidget.env.media != widget.env.media) {
      _download = _create();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final a = widget.attachment;
    final description = _description(a, widget.env);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?description,
        ListenableBuilder(
          listenable: _download,
          builder: (context, _) => ContentCollapsible(
            title: _title,
            details:
                downloadStatusText(l10n, _download) ??
                _nonEmpty(fileDetailsText(l10n.localeName, size: a.size)),
            initiallyCollapsed: a.collapsed || _collapsedByDefault(widget.env),
            trailing: [
              DownloadButton(download: _download, size: RcIconButtonSize.small),
            ],
            child: MessageMediaPlayer(
              key: ValueKey(_link),
              media: widget.env.media,
              link: _link,
              title: _title,
              video: _nonEmpty(a.audioUrl) == null,
              secret: attachmentSecretLoader(a),
              mimeType: a.audioType ?? a.videoType,
              firstFrame: _autoDownload(
                context,
                widget.env,
                MediaKind.video,
                a.size,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FileAttachment extends StatelessWidget {
  const _FileAttachment({required this.attachment, required this.env});

  final Attachment attachment;
  final ContentEnv env;

  @override
  Widget build(BuildContext context) {
    final a = attachment;
    final link = _fileLink(a)!;
    final description = _description(a, env);
    final card = FileCard(
      media: env.media,
      title:
          _nonEmpty(a.title) ??
          Uri.tryParse(link)?.pathSegments.lastOrNull ??
          link,
      link: link,
      size: a.size,
      format: a.format,
      mimeType: a.audioType ?? a.videoType ?? a.imageType,
      secret: attachmentSecretLoader(a),
      secretJson: attachmentSecretJson(a),
      onLink: (url, label) => env.openLink(url, label: label),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: RcMetrics.of(context).spacing(4),
      children: [?description, card],
    );
  }
}

/// Cytat wiadomości (`message_link`): autor, czas jako link do oryginału, treść i
/// zagnieżdżone załączniki.
class _Quote extends StatelessWidget {
  const _Quote({
    required this.attachment,
    required this.env,
    required this.depth,
  });

  final Attachment attachment;
  final ContentEnv env;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final a = attachment;
    final author = _nonEmpty(a.authorName);
    final link = env.safeLink(a.messageLink!);
    final ts = a.ts;
    final nested = a.attachments.where(_hasContent).toList();
    return RcQuote(
      // RcQuote ma tylko poziomy odstęp (cytat z treści dostaje go z akapitów).
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(4),
          children: [
            Wrap(
              spacing: m.spacing(4),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (author != null) ...[
                  RcAvatar(
                    name: author,
                    size: m.iconSize,
                    image: env.media.userAvatar(
                      _avatarUsername(a.authorIcon) ?? author,
                      size: m.iconSize,
                      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                  Text(
                    author,
                    style: t.p2b.copyWith(color: c.fontTitlesLabels),
                  ),
                ],
                RcTapTarget(
                  onTap: link == null
                      ? null
                      : () => env.actions.onLink(link, null),
                  semanticLabel: l10n.contentGoToMessage,
                  button: false,
                  excludeVisualSemantics: true,
                  builder: (context, state) => Text(
                    ts == null
                        ? l10n.contentGoToMessage
                        : roomListTimeText(
                            l10n,
                            ts,
                            now: RoomScope.today(context),
                          ),
                    style: t.c1.copyWith(
                      color: link == null ? c.fontSecondaryInfo : c.fontInfo,
                      decoration: state.hovered || state.focused
                          ? TextDecoration.underline
                          : null,
                      decorationColor: c.fontInfo,
                    ),
                  ),
                ),
              ],
            ),
            if (a.md != null || _nonEmpty(a.text) != null)
              ContentBody(
                blocks: env.account.markdown.content(a.md, a.text),
                env: env,
              ),
            if (nested.isNotEmpty && depth < _maxDepth)
              AttachmentList(attachments: nested, env: env, depth: depth + 1),
          ],
        ),
      ),
    );
  }
}

/// Login z `author_icon` cytatu (`/avatar/<login>`): `author_name` bywa imieniem
/// i nazwiskiem, gdy serwer pokazuje prawdziwe nazwy.
String? _avatarUsername(String? icon) {
  final segments = [
    ...?Uri.tryParse(icon ?? '')?.pathSegments.where((s) => s.isNotEmpty),
  ];
  return segments.length >= 2 && segments[segments.length - 2] == 'avatar'
      ? segments.last
      : null;
}

/// Kolor paska załącznika z integracji: nazwa jak w Slacku albo `#rrggbb`.
Color? _barColor(String? color, RcColors c) {
  final value = color?.trim().toLowerCase() ?? '';
  switch (value) {
    case '':
      return null;
    case 'good':
      return c.statusFontOnSuccess;
    case 'warning':
      return c.statusFontOnWarning;
    case 'danger':
      return c.statusFontOnDanger;
  }
  var hex = value.startsWith('#') ? value.substring(1) : value;
  if (hex.length == 3) hex = hex.split('').map((d) => '$d$d').join();
  final rgb = hex.length == 6 ? int.tryParse(hex, radix: 16) : null;
  // Kolor z danych wiadomości, nie z motywu: zawsze nieprzezroczysty.
  return rgb == null ? null : Color(_opaque | rgb);
}

const _opaque = 0xFF000000;

/// Załącznik z integracji (dawny format Slacka): kolorowy pasek, autor, tytuł, tekst, pola
/// i obraz. `collapsed` pokazuje najpierw sam tytuł.
class _Generic extends StatelessWidget {
  const _Generic({
    required this.attachment,
    required this.env,
    required this.depth,
  });

  final Attachment attachment;
  final ContentEnv env;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final a = attachment;
    final author = _nonEmpty(a.authorName);
    final title = _nonEmpty(a.title);
    final titleLink = _nonEmpty(a.titleLink);
    final image = AttachmentImage.of(a);
    final fields = _parseFields(a.fields);
    final nested = a.attachments.where(_hasContent).toList();
    final authorIcon = _nonEmpty(a.authorIcon);
    final authorLink = _nonEmpty(a.authorLink);

    Widget link(String text, String? url, TextStyle style) => RcTapTarget(
      onTap: url == null ? null : () => env.openLink(url, label: text),
      button: false,
      builder: (context, state) => Text(
        text,
        style: url == null
            ? style
            : style.copyWith(
                color: c.fontInfo,
                decoration: state.hovered || state.focused
                    ? TextDecoration.underline
                    : null,
                decorationColor: c.fontInfo,
              ),
      ),
    );

    final content = [
      if (_nonEmpty(a.text) != null || a.md != null)
        ContentBody(
          blocks: env.account.markdown.content(a.md, a.text),
          env: env,
        ),
      if (fields.isNotEmpty) _Fields(fields: fields, env: env),
      if (image != null)
        AttachmentImageBox(
          image: GalleryImage(
            title: title ?? image.link,
            image: image,
            thumb: attachmentImageOf(env.media, a, image.link),
            full: attachmentImageOf(env.media, a, image.link),
          ),
          autoLoad: _autoDownload(context, env, MediaKind.image, a.imageSize),
          size: a.imageSize,
          label: context.l10n.a11yAttachmentNamed(
            context.l10n.a11yImage,
            _nonEmpty(a.imageAlt) ?? title ?? image.link,
          ),
        ),
      if (nested.isNotEmpty && depth < _maxDepth)
        AttachmentList(attachments: nested, env: env, depth: depth + 1),
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: content,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(
            color: _barColor(a.color, c) ?? c.strokeLight,
            width: m.borderMedium,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: m.spacing(8)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: m.spacing(4),
          children: [
            if (author != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: m.spacing(4),
                children: [
                  if (authorIcon != null)
                    RcAvatar(
                      name: author,
                      size: m.iconSize,
                      image: env.media.attachmentImage(authorIcon),
                    ),
                  Flexible(
                    child: link(
                      author,
                      authorLink,
                      t.c2.copyWith(color: c.fontHint),
                    ),
                  ),
                ],
              ),
            if (title != null && a.collapsed)
              ContentCollapsible(
                title: title,
                initiallyCollapsed: true,
                child: column,
              )
            else ...[
              if (title != null)
                link(
                  title,
                  titleLink,
                  t.p2b.copyWith(color: c.fontTitlesLabels),
                ),
              if (content.isNotEmpty) column,
            ],
          ],
        ),
      ),
    );
  }
}

/// Pole załącznika z integracji (`fields`): krótkie stoją po dwa w wierszu.
typedef _Field = ({String title, String value, bool short});

/// Pola z surowego JSON-u; wpisy bez tytułu i wartości (albo w złym kształcie) pomija.
List<_Field> _parseFields(List<Object?> raw) => [
  for (final item in raw)
    if (item case final Map<String, Object?> json)
      if ((
            title: '${json['title'] ?? ''}'.trim(),
            value: '${json['value'] ?? ''}'.trim(),
            short: json['short'] == true,
          )
          case final f when f.title.isNotEmpty || f.value.isNotEmpty)
        f,
];

class _Fields extends StatelessWidget {
  const _Fields({required this.fields, required this.env});

  final List<_Field> fields;
  final ContentEnv env;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final options = env.account.markdown.options;
    // Jak w oryginale: tytuł i wartość w markdownie, a pole bez wartości zwykłym tekstem.
    // Treść ma własny styl bazowy, więc pogrubienie tytułu idzie przez drzewo.
    Widget field(_Field f) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (f.title.isNotEmpty && f.value.isEmpty)
          Text(f.title, style: t.p2b.copyWith(color: c.fontTitlesLabels))
        else if (f.title.isNotEmpty)
          ContentBody(
            blocks: [
              for (final block in markdownBlocks(f.title, options: options))
                if (block is MdParagraph)
                  MdParagraph([MdBold(block.children)])
                else
                  block,
            ],
            env: env,
          ),
        if (f.value.isNotEmpty)
          ContentBody(
            blocks: markdownBlocks(f.value, options: options),
            env: env,
          ),
      ],
    );
    final rows = <Widget>[];
    for (var i = 0; i < fields.length; i++) {
      final f = fields[i];
      final next = i + 1 < fields.length ? fields[i + 1] : null;
      if (f.short && next != null && next.short) {
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: m.spacing(8),
            children: [
              Expanded(child: field(f)),
              Expanded(child: field(next)),
            ],
          ),
        );
        i++;
      } else {
        rows.add(field(f));
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(4),
      children: rows,
    );
  }
}
