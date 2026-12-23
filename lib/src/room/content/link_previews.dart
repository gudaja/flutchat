import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/content/collapsible.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Dane karty podglądu linku z metadanych OpenGraph, które pobrał serwer.
typedef _Preview = ({
  String url,
  String? title,
  String? description,
  String? image,
});

String? _text(Json meta, List<String> keys) {
  for (final key in keys) {
    if (meta[key] case final String value when value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return null;
}

bool _isHttp(Uri uri) => uri.isScheme('http') || uri.isScheme('https');

_Preview? _preview(UrlPreview preview) {
  final url = preview.url.trim();
  final uri = Uri.tryParse(url);
  if (preview.ignoreParse || uri == null || !_isHttp(uri)) return null;
  final meta = preview.meta;
  final title = _text(meta, const ['ogTitle', 'twitterTitle', 'pageTitle']);
  final description = _text(meta, const [
    'ogDescription',
    'twitterDescription',
    'description',
  ]);
  // Względny adres obrazu odnosi się do strony z podglądem, nie do naszego serwera.
  final imageLink = _text(meta, const [
    'ogImage',
    'ogImageUrl',
    'ogImageSecureUrl',
    'twitterImage',
  ]);
  final image = switch (imageLink == null ? null : Uri.tryParse(imageLink)) {
    final link? => uri.resolveUri(link),
    null => null,
  };
  final imageUrl = image != null && _isHttp(image) ? '$image' : null;
  if (title == null && description == null && imageUrl == null) return null;
  return (url: url, title: title, description: description, image: imageUrl);
}

/// Podglądy linków z wiadomości (MSG-20); null, gdy serwer nie podał żadnego z treścią.
Widget? messageLinkPreviews(Message message, ContentEnv env) {
  final previews = [for (final preview in message.urls) ?_preview(preview)];
  if (previews.isEmpty) return null;
  return _LinkPreviews(previews: previews, env: env);
}

class _LinkPreviews extends StatelessWidget {
  const _LinkPreviews({required this.previews, required this.env});

  final List<_Preview> previews;
  final ContentEnv env;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final collapsed =
        env.session.me.preferences['collapseMediaByDefault'] == true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(4),
      children: [
        for (final p in previews)
          ContentCollapsible(
            title: l10n.contentLinkPreview,
            initiallyCollapsed: collapsed,
            child: RcLinkPreviewCard(
              url: p.url,
              title: p.title,
              description: p.description,
              // Obcy host: bez danych logowania (decyduje klient plików konta).
              image: p.image == null
                  ? null
                  : env.media.attachmentImage(p.image!),
              onTap: () => env.openLink(p.url),
            ),
          ),
      ],
    );
  }
}
