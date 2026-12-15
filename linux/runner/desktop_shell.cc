#include "desktop_shell.h"

#include <dlfcn.h>
#include <gio/gdesktopappinfo.h>
#include <glib/gstdio.h>

#include <cstring>
#include <string>

typedef struct _AppIndicator AppIndicator;

// What the shell uses of libayatana-appindicator3, loaded at run time so that
// the app also starts without it.
struct Indicator {
  AppIndicator* instance;
  void (*set_menu)(AppIndicator*, GtkMenu*);
  void (*set_icon_full)(AppIndicator*, const gchar*, const gchar*);
  void (*set_label)(AppIndicator*, const gchar*, const gchar*);
  void (*set_title)(AppIndicator*, const gchar*);
};

namespace {

// AppIndicatorCategory and AppIndicatorStatus.
constexpr int kCategoryCommunications = 1;
constexpr int kStatusActive = 1;

template <typename Function>
bool Resolve(void* library, const char* name, Function* function) {
  *function = reinterpret_cast<Function>(dlsym(library, name));
  return *function != nullptr;
}

Indicator* CreateIndicator(const gchar* icon) {
  void* library = dlopen("libayatana-appindicator3.so.1", RTLD_LAZY);
  if (library == nullptr) {
    library = dlopen("libappindicator3.so.1", RTLD_LAZY);
  }
  if (library == nullptr) {
    return nullptr;
  }
  AppIndicator* (*create)(const gchar*, const gchar*, int) = nullptr;
  void (*set_status)(AppIndicator*, int) = nullptr;
  Indicator indicator = {};
  if (!Resolve(library, "app_indicator_new", &create) ||
      !Resolve(library, "app_indicator_set_status", &set_status) ||
      !Resolve(library, "app_indicator_set_menu", &indicator.set_menu) ||
      !Resolve(library, "app_indicator_set_icon_full",
               &indicator.set_icon_full) ||
      !Resolve(library, "app_indicator_set_label", &indicator.set_label) ||
      !Resolve(library, "app_indicator_set_title", &indicator.set_title)) {
    return nullptr;
  }
  indicator.instance = create(APPLICATION_ID, icon, kCategoryCommunications);
  set_status(indicator.instance, kStatusActive);
  return new Indicator(indicator);
}

gchar* BundledIcon(const gchar* name) {
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable == nullptr) {
    return nullptr;
  }
  g_autofree gchar* directory = g_path_get_dirname(executable);
  return g_build_filename(directory, "data", "flutter_assets", "assets",
                          "icon", name, nullptr);
}

// An AppImage runs from a new mount at each launch: what outlives the app must
// name the AppImage file itself. APPIMAGE alone could come from another
// AppImage that launched this copy.
const gchar* AppImage() {
  const gchar* appimage = g_getenv("APPIMAGE");
  const gchar* appdir = g_getenv("APPDIR");
  if (appimage == nullptr || appdir == nullptr) {
    return nullptr;
  }
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  return executable != nullptr && g_str_has_prefix(executable, appdir)
             ? appimage
             : nullptr;
}

// The icon named by the desktop entries, copied out of an AppImage.
gchar* EntryIcon(const gchar* bundled) {
  if (bundled == nullptr || AppImage() == nullptr) {
    return g_strdup(bundled);
  }
  gchar* path =
      g_build_filename(g_get_user_data_dir(), "icons", "hicolor", "256x256",
                       "apps", APPLICATION_ID ".png", nullptr);
  g_autofree gchar* directory = g_path_get_dirname(path);
  g_mkdir_with_parents(directory, 0700);
  g_autoptr(GFile) source = g_file_new_for_path(bundled);
  g_autoptr(GFile) target = g_file_new_for_path(path);
  if (!g_file_copy(source, target, G_FILE_COPY_OVERWRITE, nullptr, nullptr,
                   nullptr, nullptr)) {
    g_free(path);
    return g_strdup(bundled);
  }
  return path;
}

gchar* AutostartPath() {
  return g_build_filename(g_get_user_config_dir(), "autostart",
                          APPLICATION_ID ".desktop", nullptr);
}

// An Exec argument as the Desktop Entry Specification asks, quoted only when
// needed: xdg-open's generic mode (xdg-utils 1.1) keeps the quotes in the path.
std::string ExecArgument(const gchar* path) {
  bool quote = strpbrk(path, " \t\n\"'\\><~|&;$*?#()`") != nullptr;
  std::string argument = quote ? "\"" : "";
  for (const gchar* c = path; *c != '\0'; c++) {
    switch (*c) {
      case '"':
      case '`':
      case '$':
        argument += '\\';
        break;
      case '\\':
        argument += "\\\\\\";
        break;
      case '%':
        argument += '%';
        break;
    }
    argument += *c;
  }
  return quote ? argument + "\"" : argument;
}

std::string Executable() {
  if (const gchar* appimage = AppImage()) {
    return ExecArgument(appimage);
  }
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  return ExecArgument(executable != nullptr ? executable : "cladonia");
}

// At login, the app starts in the tray, without its window.
std::string AutostartEntry(const gchar* icon) {
  return std::string("[Desktop Entry]\n") +
         "Type=Application\n"
         "Name=Cladonia\n"
         "Exec=" + Executable() + " --autostart\n"
         "Icon=" + (icon != nullptr ? icon : "") + "\n"
         "Terminal=false\n"
         "X-GNOME-Autostart-enabled=true\n";
}

constexpr char kDesktopId[] = APPLICATION_ID ".desktop";
constexpr char kLinkType[] = "x-scheme-handler/cladonia";

std::string ApplicationEntry(const gchar* icon) {
  return std::string("[Desktop Entry]\n") +
         "Type=Application\n"
         "Name=Cladonia\n"
         "Exec=" + Executable() + " %u\n"
         "Icon=" + (icon != nullptr ? icon : "") + "\n"
         "Terminal=false\n"
         "Categories=Network;\n"
         "MimeType=" + kLinkType + ";\n";
}

// The website's pairing links open this copy of the app, wherever its folder
// is now. The entry also puts the app in the applications menu.
void RegisterLinkScheme(const gchar* icon) {
  g_autofree gchar* path = g_build_filename(
      g_get_user_data_dir(), "applications", kDesktopId, nullptr);
  std::string entry = ApplicationEntry(icon);
  g_autofree gchar* contents = nullptr;
  if (!g_file_get_contents(path, &contents, nullptr, nullptr) ||
      entry != contents) {
    g_autofree gchar* directory = g_path_get_dirname(path);
    g_mkdir_with_parents(directory, 0700);
    g_file_set_contents(path, entry.c_str(), -1, nullptr);
  }

  g_autoptr(GKeyFile) mimeapps = g_key_file_new();
  g_autofree gchar* mimeapps_path =
      g_build_filename(g_get_user_config_dir(), "mimeapps.list", nullptr);
  g_autofree gchar* handler = nullptr;
  if (g_key_file_load_from_file(mimeapps, mimeapps_path, G_KEY_FILE_NONE,
                                nullptr)) {
    handler = g_key_file_get_string(mimeapps, "Default Applications",
                                    kLinkType, nullptr);
  }
  if (g_strcmp0(handler, kDesktopId) == 0) {
    return;
  }
  g_autoptr(GDesktopAppInfo) app = g_desktop_app_info_new(kDesktopId);
  if (app != nullptr) {
    g_app_info_set_as_default_for_type(G_APP_INFO(app), kLinkType, nullptr);
  }
}

// Only when the system starts this copy of the app: the folder may have moved
// since.
bool LoginItemEnabled(const gchar* icon) {
  g_autofree gchar* path = AutostartPath();
  g_autofree gchar* contents = nullptr;
  if (!g_file_get_contents(path, &contents, nullptr, nullptr)) {
    return false;
  }
  return AutostartEntry(icon) == contents;
}

bool SetLoginItem(bool enabled, const gchar* icon) {
  g_autofree gchar* path = AutostartPath();
  if (enabled) {
    g_autofree gchar* directory = g_path_get_dirname(path);
    g_mkdir_with_parents(directory, 0700);
    g_file_set_contents(path, AutostartEntry(icon).c_str(), -1, nullptr);
  } else {
    g_unlink(path);
  }
  return LoginItemEnabled(icon);
}

FlValue* ValueAt(FlValue* map, const gchar* key, FlValueType type) {
  if (map == nullptr || fl_value_get_type(map) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  FlValue* value = fl_value_lookup_string(map, key);
  return value != nullptr && fl_value_get_type(value) == type ? value
                                                               : nullptr;
}

void SetLabel(GtkWidget* item, FlValue* texts, const gchar* key) {
  if (FlValue* text = ValueAt(texts, key, FL_VALUE_TYPE_STRING)) {
    gtk_menu_item_set_label(GTK_MENU_ITEM(item), fl_value_get_string(text));
  }
}

}  // namespace

DesktopShell::DesktopShell(GtkWindow* window, FlBinaryMessenger* messenger)
    : window_(window),
      icon_(BundledIcon("app.png")),
      unread_icon_(BundledIcon("app-unread.png")),
      entry_icon_(EntryIcon(icon_)) {
  if (icon_ != nullptr) {
    gtk_window_set_icon_from_file(window_, icon_, nullptr);
  }
  RegisterLinkScheme(entry_icon_);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel_ = fl_method_channel_new(messenger, "cladonia/desktop",
                                   FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel_, OnMethodCall, this,
                                            nullptr);

  menu_ = gtk_menu_new();
  g_object_ref_sink(menu_);
  open_item_ = gtk_menu_item_new_with_label("Open Cladonia");
  login_item_ = gtk_check_menu_item_new_with_label("Open at login");
  quit_item_ = gtk_menu_item_new_with_label("Quit Cladonia");
  g_signal_connect(open_item_, "activate", G_CALLBACK(OnOpen), this);
  login_handler_ = g_signal_connect(login_item_, "toggled",
                                    G_CALLBACK(OnLoginToggled), this);
  g_signal_connect(quit_item_, "activate", G_CALLBACK(OnQuit), this);
  GtkMenuShell* shell = GTK_MENU_SHELL(menu_);
  gtk_menu_shell_append(shell, open_item_);
  gtk_menu_shell_append(shell, gtk_separator_menu_item_new());
  gtk_menu_shell_append(shell, login_item_);
  gtk_menu_shell_append(shell, gtk_separator_menu_item_new());
  gtk_menu_shell_append(shell, quit_item_);
  gtk_widget_show_all(menu_);
  ShowLoginItem(LoginItemEnabled(entry_icon_));

  if (icon_ != nullptr) {
    indicator_ = CreateIndicator(icon_);
  }
  if (indicator_ != nullptr) {
    indicator_->set_menu(indicator_->instance, GTK_MENU(menu_));
    indicator_->set_title(indicator_->instance, "Cladonia");
  }

  system_bus_ = g_bus_get_sync(G_BUS_TYPE_SYSTEM, nullptr, nullptr);
  if (system_bus_ != nullptr) {
    sleep_subscription_ = g_dbus_connection_signal_subscribe(
        system_bus_, "org.freedesktop.login1", "org.freedesktop.login1.Manager",
        "PrepareForSleep", "/org/freedesktop/login1", nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE, OnSleep, this, nullptr);
  }
}

DesktopShell::~DesktopShell() {
  if (sleep_subscription_ != 0) {
    g_dbus_connection_signal_unsubscribe(system_bus_, sleep_subscription_);
  }
  g_clear_object(&system_bus_);
  if (indicator_ != nullptr) {
    g_object_unref(indicator_->instance);
    delete indicator_;
  }
  g_object_unref(menu_);
  g_clear_object(&channel_);
  g_free(icon_);
  g_free(unread_icon_);
  g_free(entry_icon_);
}

// A StatusNotifierWatcher shows the indicator: KDE, or GNOME with its
// AppIndicator extension, for instance.
bool DesktopShell::HasTray() const {
  if (indicator_ == nullptr) {
    return false;
  }
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) {
    return false;
  }
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "NameHasOwner",
      g_variant_new("(s)", "org.kde.StatusNotifierWatcher"),
      G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, 500, nullptr, nullptr);
  gboolean owned = FALSE;
  if (reply != nullptr) {
    g_variant_get(reply, "(b)", &owned);
  }
  return owned;
}

void DesktopShell::OpenWindow() { gtk_window_present(window_); }

void DesktopShell::ShowLoginItem(bool enabled) {
  g_signal_handler_block(login_item_, login_handler_);
  gtk_check_menu_item_set_active(GTK_CHECK_MENU_ITEM(login_item_), enabled);
  g_signal_handler_unblock(login_item_, login_handler_);
}

void DesktopShell::ShowUnread(gint64 count, const gchar* label) {
  if (indicator_ == nullptr) {
    return;
  }
  g_autofree gchar* number =
      count > 0 ? g_strdup_printf("%" G_GINT64_FORMAT, count) : g_strdup("");
  // Some desktops show no label: the badge then says that notifications wait.
  const gchar* icon =
      count > 0 && unread_icon_ != nullptr ? unread_icon_ : icon_;
  indicator_->set_label(indicator_->instance, number, "999");
  indicator_->set_icon_full(indicator_->instance, icon, label);
  indicator_->set_title(indicator_->instance, label);
}

void DesktopShell::OnMethodCall(FlMethodChannel* channel, FlMethodCall* call,
                                gpointer user_data) {
  auto* self = static_cast<DesktopShell*>(user_data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlValue) result = nullptr;
  if (strcmp(method, "texts") == 0) {
    SetLabel(self->open_item_, args, "open");
    SetLabel(self->login_item_, args, "openAtLogin");
    SetLabel(self->quit_item_, args, "quit");
  } else if (strcmp(method, "unread") == 0) {
    FlValue* count = ValueAt(args, "count", FL_VALUE_TYPE_INT);
    FlValue* label = ValueAt(args, "label", FL_VALUE_TYPE_STRING);
    self->ShowUnread(count != nullptr ? fl_value_get_int(count) : 0,
                     label != nullptr ? fl_value_get_string(label)
                                      : "Cladonia");
  } else if (strcmp(method, "showWindow") == 0) {
    self->OpenWindow();
  } else if (strcmp(method, "loginItem") == 0) {
    result = fl_value_new_bool(LoginItemEnabled(self->entry_icon_));
  } else if (strcmp(method, "setLoginItem") == 0) {
    bool wanted = args != nullptr &&
                  fl_value_get_type(args) == FL_VALUE_TYPE_BOOL &&
                  fl_value_get_bool(args);
    bool enabled = SetLoginItem(wanted, self->entry_icon_);
    self->ShowLoginItem(enabled);
    result = fl_value_new_bool(enabled);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, result, nullptr);
}

bool DesktopShell::HideToTray() {
  if (!HasTray()) {
    return false;
  }
  gtk_widget_hide(GTK_WIDGET(window_));
  return true;
}

void DesktopShell::OnOpen(GtkMenuItem* item, gpointer user_data) {
  static_cast<DesktopShell*>(user_data)->OpenWindow();
}

void DesktopShell::OnLoginToggled(GtkCheckMenuItem* item, gpointer user_data) {
  auto* self = static_cast<DesktopShell*>(user_data);
  self->ShowLoginItem(
      SetLoginItem(gtk_check_menu_item_get_active(item), self->entry_icon_));
}

void DesktopShell::OnQuit(GtkMenuItem* item, gpointer user_data) {
  g_application_quit(g_application_get_default());
}

void DesktopShell::OnSleep(GDBusConnection* connection, const gchar* sender,
                           const gchar* path, const gchar* interface,
                           const gchar* signal, GVariant* parameters,
                           gpointer user_data) {
  auto* self = static_cast<DesktopShell*>(user_data);
  gboolean going_to_sleep = TRUE;
  g_variant_get(parameters, "(b)", &going_to_sleep);
  if (!going_to_sleep) {
    fl_method_channel_invoke_method(self->channel_, "woke", nullptr, nullptr,
                                    nullptr, nullptr);
  }
}
