/// Typowane drzewo treści wiadomości z pola `md` Rocket.Chat.
///
/// [messageBlocks] daje bloki do wyświetlenia, [plainText] jednowierszowy
/// tekst do podglądu i powiadomień.
library;

import 'package:rc_core/src/md/message_blocks.dart';
import 'package:rc_core/src/md/plain_text.dart';

export 'src/md/markdown_options.dart';
export 'src/md/markdown_parser.dart' show markdownStepBudget, markdownToMd;
export 'src/md/message_blocks.dart';
export 'src/md/nodes.dart';
export 'src/md/parser.dart';
export 'src/md/plain_text.dart';
export 'src/md/urls.dart'
    show clickableUrlSchemes, isClickableUrl, normalizeMdUrl;
