#include "my_application.h"

int main(int argc, char** argv) {
  // X11 first (XWayland on a Wayland desktop): there KDE leaves an undecorated window alone,
  // so our own title bar is the only one. Plain Wayland if there's no X11.
  gdk_set_allowed_backends("x11,*");
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
