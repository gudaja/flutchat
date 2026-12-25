#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include <cstdlib>
#include <cstring>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  FlMethodChannel* desktop_channel;
  FlMethodChannel* network_channel;
  // Start z systemem z --start-in-tray (lib/src/desktop/autostart.dart).
  gboolean start_in_tray;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static gboolean tray_available();

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  // Start w zasobniku: okno zostaje schowane, jeśli panel ma zasobnik (inaczej nie
  // dałoby się go pokazać). Dart pokaże je, gdy ikony nie uda się utworzyć.
  if (self->start_in_tray && tray_available()) return;
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Rysuje widżet w głębi widoku Fluttera, a GTK pomija widżety, które same nie prosiły
// o nowy układ.
static void queue_resize_all(GtkWidget* widget, gpointer user_data) {
  gtk_widget_queue_resize(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), queue_resize_all, nullptr);
  }
}

// Układa widok Fluttera od nowa po każdym pokazaniu okna.
//
// Na Wayland Flutter 3.50 rysuje do podpowierzchni (wl_subsurface) okna. GTK niszczy
// powierzchnię okna przy schowaniu i tworzy nową przy pokazaniu, a silnik szuka jej
// w „map” widoku, czyli zanim powstanie, i drugi raz dopiero przy zmianie rozmiaru
// (fl_view_renderer_subsurface.cc). Okno wracające z zasobnika było więc czarne.
// „map-event” okna przychodzi już po utworzeniu nowej powierzchni.
static gboolean map_event_cb(GtkWidget* window, GdkEvent* event,
                             gpointer user_data) {
  queue_resize_all(GTK_WIDGET(user_data), nullptr);
  return FALSE;
}

// --- Kanał flutchat/desktop (lib/src/desktop/desktop_channel.dart) ---------

// Czy panel przyjmuje ikony StatusNotifierItem (zasobnik). Bez niego ikona
// tray_manager jest niewidoczna, więc zamykanie do zasobnika byłoby pułapką.
static gboolean tray_available() {
  g_autoptr(GError) error = nullptr;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (bus == nullptr) return FALSE;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "NameHasOwner",
      g_variant_new("(s)", "org.kde.StatusNotifierWatcher"),
      G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, 1000, nullptr, &error);
  if (reply == nullptr) return FALSE;
  gboolean has_owner = FALSE;
  g_variant_get(reply, "(b)", &has_owner);
  return has_owner;
}

// Ostatni licznik z Darta i wyróżnienie po requestAttention (do zdarzenia
// fokusu): każde Update wysyła oba, więc nowy licznik nie gasi wyróżnienia.
static gint64 launcher_count = 0;
static gboolean launcher_count_visible = FALSE;
static gboolean launcher_attention = FALSE;

// Licznik i wyróżnienie ikony w doku (com.canonical.Unity.LauncherEntry:
// Ubuntu Dock, Dash to Dock, KDE Plasma, Plank).
static void set_launcher_entry(gint64 count, gboolean count_visible,
                               gboolean urgent) {
  launcher_count = count;
  launcher_count_visible = count_visible;
  urgent = urgent || launcher_attention;
  g_autoptr(GError) error = nullptr;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  if (bus == nullptr) return;
  GVariantBuilder props;
  g_variant_builder_init(&props, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&props, "{sv}", "count", g_variant_new_int64(count));
  g_variant_builder_add(&props, "{sv}", "count-visible",
                        g_variant_new_boolean(count_visible));
  g_variant_builder_add(&props, "{sv}", "urgent",
                        g_variant_new_boolean(urgent));
  g_dbus_connection_emit_signal(
      bus, nullptr, "/io/github/gudaja/flutchat/LauncherEntry",
      "com.canonical.Unity.LauncherEntry", "Update",
      g_variant_new("(sa{sv})", "application://" APPLICATION_ID ".desktop",
                    &props),
      &error);
}

// Wyróżnienie w doku: na Wayland GTK 3 pomija wskazówkę pilności okna, a doki
// czytają pole urgent z LauncherEntry.
static void set_launcher_attention(gboolean attention) {
  if (launcher_attention == attention) return;
  launcher_attention = attention;
  set_launcher_entry(launcher_count, launcher_count_visible, FALSE);
}

static gboolean focus_in_cb(GtkWidget* widget, GdkEvent* event,
                            gpointer user_data) {
  gtk_window_set_urgency_hint(GTK_WINDOW(widget), FALSE);
  set_launcher_attention(FALSE);
  return FALSE;
}

static FlValue* lookup(FlValue* args, const gchar* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  return fl_value_lookup_string(args, key);
}

static void desktop_method_cb(FlMethodChannel* channel, FlMethodCall* call,
                              gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, "trayAvailable") == 0) {
    response = FL_METHOD_RESPONSE(
        fl_method_success_response_new(fl_value_new_bool(tray_available())));
  } else if (strcmp(method, "requestAttention") == 0) {
    // Schowane okno może nadal uchodzić za aktywne (bez zdarzenia utraty fokusu).
    if (self->window != nullptr &&
        !(gtk_widget_get_visible(GTK_WIDGET(self->window)) &&
          gtk_window_is_active(self->window))) {
      gtk_window_set_urgency_hint(self->window, TRUE);
      set_launcher_attention(TRUE);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "setLauncherEntry") == 0) {
    FlValue* count = lookup(args, "count");
    FlValue* visible = lookup(args, "countVisible");
    FlValue* urgent = lookup(args, "urgent");
    set_launcher_entry(
        count != nullptr && fl_value_get_type(count) == FL_VALUE_TYPE_INT
            ? fl_value_get_int(count)
            : 0,
        visible != nullptr && fl_value_get_type(visible) == FL_VALUE_TYPE_BOOL &&
            fl_value_get_bool(visible),
        urgent != nullptr && fl_value_get_type(urgent) == FL_VALUE_TYPE_BOOL &&
            fl_value_get_bool(urgent));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

// --- Kanał flutchat/network (lib/src/desktop/network_channel.dart) ---------

// GNetworkMonitor śledzi tablicę tras jądra (netlink), więc zgłasza też włączenie
// i rozłączenie VPN, niezależnie od programu, który go obsługuje.
static void network_changed_cb(GNetworkMonitor* monitor, gboolean available,
                               gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->network_channel == nullptr) return;
  fl_method_channel_invoke_method(self->network_channel, "changed", nullptr,
                                  nullptr, nullptr, nullptr);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Druga kopia aplikacji (przy jednej uruchomionej kopii) aktywuje pierwszą:
  // zamiast nowego okna pokazujemy istniejące, także schowane do zasobnika.
  if (self->window != nullptr) {
    gtk_widget_show(GTK_WIDGET(self->window));
    gtk_window_present(self->window);
    if (self->desktop_channel != nullptr) {
      fl_method_channel_invoke_method(self->desktop_channel, "activated",
                                      nullptr, nullptr, nullptr, nullptr);
    }
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  // Zamknięte okno zeruje wskaźnik: aktywacja z drugiej kopii w czasie kończenia pracy
  // nie sięga wtedy do zwolnionej pamięci.
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&self->window));
  g_signal_connect(window, "focus-in-event", G_CALLBACK(focus_in_cb), nullptr);
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "flutchat");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  g_signal_connect_object(window, "map-event", G_CALLBACK(map_event_cb), view,
                          static_cast<GConnectFlags>(0));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->desktop_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), "flutchat/desktop",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->desktop_channel, desktop_method_cb, self, nullptr);

  self->network_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), "flutchat/network",
      FL_METHOD_CODEC(codec));
  g_signal_connect_object(g_network_monitor_get_default(), "network-changed",
                          G_CALLBACK(network_changed_cb), self,
                          static_cast<GConnectFlags>(0));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  for (gchar** arg = *arguments + 1; *arg != nullptr; arg++) {
    if (strcmp(*arg, "--start-in-tray") == 0) self->start_in_tray = TRUE;
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  // FALSE: GApplication obsłuży jeszcze wiersz poleceń sygnałem „command-line”, z którego
  // app_links czyta link (rocketchat://…). W drugiej kopii (przy jednej uruchomionej) idzie
  // on przez D-Bus do pierwszej, a druga kończy pracę. Bez linku nic się nie zmienia.
  return FALSE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->desktop_channel);
  g_clear_object(&self->network_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

// Jedna uruchomiona kopia (GApplication na D-Bus): druga aktywuje pierwszą
// i kończy pracę. Wersja debug pozwala na wiele kopii, żeby uruchomienia
// deweloperskie i testowe na wspólnej sesji D-Bus nie zamykały się nawzajem.
// FLUTCHAT_SINGLE_INSTANCE=1 włącza, =0 wyłącza to zachowanie w każdej wersji.
static gboolean single_instance() {
  const gchar* env = g_getenv("FLUTCHAT_SINGLE_INSTANCE");
  if (env != nullptr && env[0] != '\0') return strcmp(env, "0") != 0;
#ifdef NDEBUG
  return TRUE;
#else
  return FALSE;
#endif
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);
  // Bez nazwy GLib podaje identyfikator, a ikona w zasobniku (Title elementu SNI) i lista
  // aplikacji w panelu pokazywały „io.github.gudaja.flutchat” (NAP-17).
  g_set_application_name("flutchat");

  return MY_APPLICATION(g_object_new(
      my_application_get_type(), "application-id", APPLICATION_ID, "flags",
      // HANDLES_COMMAND_LINE i HANDLES_OPEN: wiersz poleceń z linkiem trafia do działającej
      // kopii (app_links, lib/src/links/link_source.dart).
      (single_instance() ? G_APPLICATION_DEFAULT_FLAGS
                         : G_APPLICATION_NON_UNIQUE) |
          G_APPLICATION_HANDLES_COMMAND_LINE | G_APPLICATION_HANDLES_OPEN,
      nullptr));
}
