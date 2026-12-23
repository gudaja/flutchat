{{flutter_js}}
{{flutter_build_config}}

// CanvasKit i fonty zapasowe (emoji, Roboto) z plików aplikacji: bez tego silnik pobiera je
// z sieci dostarczania treści Google (NAP-16).
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
    fontFallbackBaseUrl: "fonts/",
  },
});
