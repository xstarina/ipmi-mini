// SPDX-License-Identifier: MIT
// JWM embeds this GTK button by its WM_CLASS instance.
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <gtk/gtk.h>

static gboolean refresh(gpointer data)
{
    GtkButton *button = GTK_BUTTON(data);
    struct ifaddrs *list;
    char address[INET_ADDRSTRLEN] = "No IPv4";

    if (getifaddrs(&list) != 0)
        return G_SOURCE_CONTINUE;
    for (struct ifaddrs *it = list; it; it = it->ifa_next) {
        if (!it->ifa_addr || it->ifa_addr->sa_family != AF_INET ||
            !(it->ifa_flags & IFF_UP) || (it->ifa_flags & IFF_LOOPBACK))
            continue;
        const struct sockaddr_in *ip = (const struct sockaddr_in *)it->ifa_addr;
        if (ip->sin_addr.s_addr != INADDR_ANY &&
            inet_ntop(AF_INET, &ip->sin_addr, address, sizeof address))
            break;
    }
    freeifaddrs(list);
    if (g_strcmp0(gtk_button_get_label(button), address) != 0)
        gtk_button_set_label(button, address);
    return G_SOURCE_CONTINUE;
}

static void settings(void)
{
    g_spawn_command_line_async("/usr/local/bin/ipmi-network", NULL);
}

int main(int argc, char **argv)
{
    gtk_init(&argc, &argv);
    GtkWidget *window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(window), "ipmi-address");
    gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
    gtk_window_set_accept_focus(GTK_WINDOW(window), FALSE);
    gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);

    GtkWidget *button = gtk_button_new_with_label("No IPv4");
    gtk_widget_set_tooltip_text(button, "Network settings");
    GtkCssProvider *style = gtk_css_provider_new();
    gtk_css_provider_load_from_data(style,
        "button { background: #243950; color: #f6faff; font: bold 10pt DejaVu Sans;"
        " border: none; border-radius: 0; padding: 0; min-height: 0;"
        " box-shadow: none; text-shadow: none; }"
        "button:hover { background: #126b93; }", -1, NULL);
    gtk_style_context_add_provider(gtk_widget_get_style_context(button),
        GTK_STYLE_PROVIDER(style), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(style);
    gtk_container_add(GTK_CONTAINER(window), button);
    g_signal_connect(button, "clicked", G_CALLBACK(settings), NULL);
    g_signal_connect(window, "destroy", G_CALLBACK(gtk_main_quit), NULL);
    refresh(button);
    g_timeout_add_seconds(2, refresh, button);
    gtk_widget_show_all(window);
    gtk_main();
    return 0;
}
