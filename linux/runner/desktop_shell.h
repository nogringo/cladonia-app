#ifndef RUNNER_DESKTOP_SHELL_H_
#define RUNNER_DESKTOP_SHELL_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

struct Indicator;

// The app beyond its window (app.md, section 4.8): an icon in the system tray
// with the unread count and a menu, the launch at login, a window that closes
// to that icon, the wake from sleep, and the `cladonia://` links. It answers
// the same channel as the Mac's DesktopShell.
//
// The tray icon needs libayatana-appindicator3 (or libappindicator3) and a
// desktop that shows StatusNotifierItems. Without them, closing the window
// quits the app, as it would otherwise run unseen.
class DesktopShell {
 public:
  DesktopShell(GtkWindow* window, FlBinaryMessenger* messenger);
  ~DesktopShell();

  // Whether the user can open the window again from the tray.
  bool HasTray() const;

  // Hides the window when the tray can open it again: the app, and its
  // connection, keep running. False to let it close, which quits the app.
  bool HideToTray();

 private:
  static void OnMethodCall(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data);
  static void OnOpen(GtkMenuItem* item, gpointer user_data);
  static void OnLoginToggled(GtkCheckMenuItem* item, gpointer user_data);
  static void OnQuit(GtkMenuItem* item, gpointer user_data);
  static void OnSleep(GDBusConnection* connection, const gchar* sender,
                      const gchar* path, const gchar* interface,
                      const gchar* signal, GVariant* parameters,
                      gpointer user_data);

  void OpenWindow();
  void ShowLoginItem(bool enabled);
  void ShowUnread(gint64 count, const gchar* label);

  GtkWindow* window_;
  FlMethodChannel* channel_;
  Indicator* indicator_ = nullptr;
  GtkWidget* menu_ = nullptr;
  GtkWidget* open_item_ = nullptr;
  GtkWidget* login_item_ = nullptr;
  GtkWidget* quit_item_ = nullptr;
  gulong login_handler_ = 0;
  gchar* icon_ = nullptr;
  gchar* unread_icon_ = nullptr;
  gchar* entry_icon_ = nullptr;
  GDBusConnection* system_bus_ = nullptr;
  guint sleep_subscription_ = 0;
};

#endif  // RUNNER_DESKTOP_SHELL_H_
