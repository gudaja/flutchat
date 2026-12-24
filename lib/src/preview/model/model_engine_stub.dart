import 'package:flutchat/src/preview/model/model_engine.dart';

/// Web: bez osobnych wątków, czytanie kawałkami w wątku interfejsu.
ModelEngine createPlatformModelEngine() => InlineModelEngine();
