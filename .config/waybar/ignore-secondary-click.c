#include <gtk/gtk.h>
#include <glib/gstdio.h>
#include <stdio.h>

enum { MAX_BAR_COUNT = 64 };

typedef struct {
    GtkWidget *canvas;
    GtkWidget *stack;
    GtkWidget *art;
    GtkWidget *capture_time;
    GtkWidget *capture_action;
    GSubprocess *status;
    guint status_timer;
    char *art_path;
    gboolean capture_view;
    gboolean capture_active;
    int capture_pid;
    GSubprocess *cava;
    GDataInputStream *input;
    float levels[MAX_BAR_COUNT];
    unsigned bars;
    int gap;
    GtkStackTransitionType slide;
    gint64 last_scroll;
} Visualizer;

static gboolean render_bars(GtkWidget *canvas, cairo_t *cr, gpointer data)
{
    Visualizer *visualizer = data;
    GdkRGBA color;
    gtk_style_context_get_color(gtk_widget_get_style_context(canvas), GTK_STATE_FLAG_NORMAL, &color);
    gdk_cairo_set_source_rgba(cr, &color);
    if (!visualizer->bars)
        return FALSE;
    const double step = (double)gtk_widget_get_allocated_width(canvas) / visualizer->bars;
    const double gap = MIN(visualizer->gap, MAX(0, step - 1));
    const double height = gtk_widget_get_allocated_height(canvas);
    for (unsigned i = 0; i < visualizer->bars; ++i) {
        const double h = 2 + MAX(0, height - 6) * visualizer->levels[i];
        cairo_rectangle(cr, i * step + gap / 2, (height - h) / 2, step - gap, h);
    }
    cairo_fill(cr);
    return FALSE;
}

static void stop_audio(Visualizer *visualizer)
{
    if (visualizer->cava)
        g_subprocess_force_exit(visualizer->cava);
    g_clear_object(&visualizer->cava);
    g_clear_object(&visualizer->input);
}

static void destroy_visualizer(GtkWidget *widget, gpointer data)
{
    (void)widget;
    Visualizer *visualizer = data;
    stop_audio(visualizer);
    if (visualizer->status_timer)
        g_source_remove(visualizer->status_timer);
    if (visualizer->status)
        g_subprocess_force_exit(visualizer->status);
    g_clear_object(&visualizer->status);
    g_clear_pointer(&visualizer->art_path, g_free);
}

static void read_audio(GObject *source, GAsyncResult *result, gpointer data)
{
    GtkWidget *revealer = data;
    Visualizer *visualizer = g_object_get_data(G_OBJECT(revealer), "genesis-visualizer");
    GDataInputStream *input = G_DATA_INPUT_STREAM(source);
    g_autofree char *line = g_data_input_stream_read_line_finish(input, result, NULL, NULL);
    if (input == visualizer->input) {
        if (line) {
            g_auto(GStrv) fields = g_strsplit(line, ";", visualizer->bars + 1);
            for (unsigned i = 0; i < visualizer->bars && fields[i]; ++i)
                visualizer->levels[i] = CLAMP(g_ascii_strtod(fields[i], NULL) / 100, 0, 1);
            gtk_widget_queue_draw(visualizer->canvas);
            g_data_input_stream_read_line_async(input, G_PRIORITY_DEFAULT, NULL, read_audio, g_object_ref(revealer));
        } else {
            stop_audio(visualizer);
        }
    }
    g_object_unref(revealer);
}

static void show_capture_widgets(GtkWidget *revealer)
{
    Visualizer *v = g_object_get_data(G_OBJECT(revealer), "genesis-visualizer");
    gtk_widget_set_visible(v->art, !v->capture_view && v->art_path && *v->art_path);
    gtk_widget_set_visible(v->capture_time, v->capture_view);
    gtk_widget_set_visible(v->capture_action, v->capture_view);
}

static void read_workspace_status(GObject *source, GAsyncResult *result, gpointer data)
{
    GtkWidget *revealer = data;
    Visualizer *v = g_object_get_data(G_OBJECT(revealer), "genesis-visualizer");
    g_autofree char *output = NULL;
    gboolean ok = g_subprocess_communicate_utf8_finish(G_SUBPROCESS(source), result, &output, NULL, NULL);
    if (G_SUBPROCESS(source) != v->status) {
        g_object_unref(revealer);
        return;
    }
    g_clear_object(&v->status);
    if (ok && output) {
        output[strcspn(output, "\r\n")] = '\0';
        g_auto(GStrv) fields = g_strsplit(output, "\t", 4);
        if (g_strv_length(fields) == 4) {
            v->capture_active = *fields[0] != '\0';
            v->capture_pid = CLAMP(g_ascii_strtoll(fields[2], NULL, 10), 0, G_MAXINT);
            if (v->capture_active) {
                int seconds = CLAMP(g_ascii_strtoll(fields[1], NULL, 10), 0, G_MAXINT);
                g_autofree char *label = seconds >= 3600
                    ? g_strdup_printf("%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                    : g_strdup_printf("%02d:%02d", seconds / 60, seconds % 60);
                gtk_label_set_text(GTK_LABEL(v->capture_time), label);
                gtk_widget_set_tooltip_text(v->capture_time,
                    g_str_equal(fields[0], "stream") ? "Streaming" : "Recording");
            }
            gtk_button_set_label(GTK_BUTTON(v->capture_action), v->capture_active ? "■" : "●");
            gtk_widget_set_sensitive(v->capture_action, !v->capture_active || v->capture_pid);
            gtk_widget_set_tooltip_text(v->capture_action, v->capture_active
                ? (v->capture_pid ? "Stop capture" : "Stop capture in the recording or streaming app")
                : "Start a new recording");
            if (g_strcmp0(fields[3], v->art_path) != 0) {
                g_free(v->art_path);
                v->art_path = g_strdup(fields[3]);
                g_autoptr(GdkPixbuf) cover = *v->art_path
                    ? gdk_pixbuf_new_from_file_at_scale(v->art_path, 20, 20, TRUE, NULL) : NULL;
                gtk_image_set_from_pixbuf(GTK_IMAGE(v->art), cover);
                if (!cover)
                    g_clear_pointer(&v->art_path, g_free);
            }
            show_capture_widgets(revealer);
        }
    }
    g_object_unref(revealer);
}

static gboolean poll_workspace_status(gpointer data)
{
    GtkWidget *revealer = data;
    Visualizer *v = g_object_get_data(G_OBJECT(revealer), "genesis-visualizer");
    if (!v->status) {
        g_autofree char *path = g_build_filename(g_get_user_config_dir(), "waybar", "workspace-media.py", NULL);
        v->status = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_SILENCE,
                                    NULL, "python3", path, NULL);
        if (v->status)
            g_subprocess_communicate_utf8_async(v->status, NULL, NULL, read_workspace_status, g_object_ref(revealer));
    }
    return G_SOURCE_CONTINUE;
}

static void capture_action(GtkButton *button, gpointer data)
{
    Visualizer *v = data;
    if (v->capture_active && !v->capture_pid)
        return;
    g_autofree char *script = g_build_filename(g_get_user_config_dir(), "hypr", "scripts", "screen-record.sh", NULL);
    g_autofree char *helper = g_build_filename(g_get_user_config_dir(), "waybar", "workspace-media.py", NULL);
    g_autofree char *pid = g_strdup_printf("%d", v->capture_pid);
    g_autoptr(GSubprocess) command = v->capture_active
        ? g_subprocess_new(G_SUBPROCESS_FLAGS_NONE, NULL, "python3", helper, "--stop", pid, NULL)
        : g_subprocess_new(G_SUBPROCESS_FLAGS_NONE, NULL, "bash", script, "start", NULL);
    if (command)
        gtk_widget_set_sensitive(GTK_WIDGET(button), FALSE);
}

static gboolean toggle_visualizer(GtkWidget *workspace)
{
    /* Waybar wraps the named workspace box in an AModule event box. */
    GtkWidget *wrapper = gtk_widget_get_parent(workspace);
    if (GTK_IS_EVENT_BOX(wrapper))
        workspace = wrapper;
    GtkWidget *parent = gtk_widget_get_parent(workspace);
    if (!GTK_IS_BOX(parent) && !GTK_IS_STACK(parent))
        return FALSE;

    GtkWidget *revealer = g_object_get_data(G_OBJECT(workspace), "genesis-revealer");
    if (!revealer) {
        GtkWidget *stack = gtk_stack_new();
        gtk_widget_set_name(stack, "genesis-workspace-slot");
        gtk_widget_add_events(stack, GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);
        gtk_stack_set_transition_duration(GTK_STACK(stack), 230);
        gtk_stack_set_homogeneous(GTK_STACK(stack), TRUE);

        GList *siblings = gtk_container_get_children(GTK_CONTAINER(parent));
        const int index = g_list_index(siblings, workspace);
        g_list_free(siblings);
        g_object_ref(workspace);
        gtk_container_remove(GTK_CONTAINER(parent), workspace);
        gtk_stack_add_named(GTK_STACK(stack), workspace, "workspaces");
        g_object_unref(workspace);

        revealer = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
        Visualizer *visualizer = g_new0(Visualizer, 1);
        visualizer->stack = stack;
        visualizer->canvas = gtk_drawing_area_new();
        gtk_widget_set_name(visualizer->canvas, "genesis-workspace-visualizer");
        gtk_widget_set_size_request(visualizer->canvas, 18, 18);
        visualizer->art = gtk_image_new();
        visualizer->capture_time = gtk_label_new("00:00");
        visualizer->capture_action = gtk_button_new_with_label("■");
        gtk_widget_set_name(visualizer->capture_action, "genesis-capture-action");
        gtk_widget_set_no_show_all(visualizer->art, TRUE);
        gtk_widget_set_no_show_all(visualizer->capture_time, TRUE);
        gtk_widget_set_no_show_all(visualizer->capture_action, TRUE);
        gtk_box_pack_start(GTK_BOX(revealer), visualizer->art, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(revealer), visualizer->canvas, TRUE, TRUE, 0);
        gtk_box_pack_start(GTK_BOX(revealer), visualizer->capture_time, FALSE, FALSE, 0);
        gtk_box_pack_start(GTK_BOX(revealer), visualizer->capture_action, FALSE, FALSE, 0);
        g_signal_connect(visualizer->capture_action, "clicked", G_CALLBACK(capture_action), visualizer);
        gtk_stack_add_named(GTK_STACK(stack), revealer, "visualizer");
        g_object_set_data_full(G_OBJECT(revealer), "genesis-visualizer", visualizer, g_free);
        g_object_set_data(G_OBJECT(workspace), "genesis-revealer", revealer);
        g_object_set_data(G_OBJECT(stack), "genesis-workspace", workspace);
        g_signal_connect(revealer, "destroy", G_CALLBACK(destroy_visualizer), visualizer);
        g_signal_connect(visualizer->canvas, "draw", G_CALLBACK(render_bars), visualizer);
        gtk_box_pack_start(GTK_BOX(parent), stack, FALSE, FALSE, 0);
        gtk_box_reorder_child(GTK_BOX(parent), stack, index);
        gtk_widget_show_all(stack);
        gtk_stack_set_visible_child(GTK_STACK(stack), workspace);
    }

    Visualizer *visualizer = g_object_get_data(G_OBJECT(revealer), "genesis-visualizer");
    const gint64 now = g_get_monotonic_time();
    const gboolean burst = visualizer->last_scroll && now - visualizer->last_scroll < 250000;
    visualizer->last_scroll = now;
    if (burst)
        return TRUE;
    GtkStack *stack = GTK_STACK(visualizer->stack);
    if (gtk_stack_get_visible_child(stack) == revealer) {
        if (!visualizer->capture_view && visualizer->capture_active) {
            visualizer->capture_view = TRUE;
            show_capture_widgets(revealer);
            return TRUE;
        }
        gtk_stack_set_visible_child(stack, workspace);
        stop_audio(visualizer);
        g_source_remove(visualizer->status_timer);
        visualizer->status_timer = 0;
    } else {
        g_autofree char *directory = g_build_filename(g_get_user_cache_dir(), "43pr", "waybar", NULL);
        g_autofree char *ui_path = g_build_filename(directory, "visualizer-ui.ini", NULL);
        g_autofree char *path = g_build_filename(directory, "visualizer.conf", NULL);
        g_autoptr(GKeyFile) settings = g_key_file_new();
        if (g_key_file_load_from_file(settings, ui_path, G_KEY_FILE_NONE, NULL)) {
            visualizer->bars = CLAMP(g_key_file_get_integer(settings, "Visualizer", "bars", NULL), 4, MAX_BAR_COUNT);
            visualizer->gap = CLAMP(g_key_file_get_integer(settings, "Visualizer", "gap", NULL), 0, 10);
            g_autofree char *position = g_key_file_get_string(settings, "Visualizer", "position", NULL);
            visualizer->slide = GTK_STACK_TRANSITION_TYPE_SLIDE_DOWN;
            if (g_strcmp0(position, "bottom") == 0)
                visualizer->slide = GTK_STACK_TRANSITION_TYPE_SLIDE_UP;
            else if (g_strcmp0(position, "left") == 0)
                visualizer->slide = GTK_STACK_TRANSITION_TYPE_SLIDE_RIGHT;
            else if (g_strcmp0(position, "right") == 0)
                visualizer->slide = GTK_STACK_TRANSITION_TYPE_SLIDE_LEFT;
        } else {
            visualizer->slide = GTK_STACK_TRANSITION_TYPE_SLIDE_DOWN;
            visualizer->bars = 16;
            visualizer->gap = 2;
            g_free(path);
            path = g_build_filename(g_get_user_config_dir(), "waybar", "visualizer.conf", NULL);
        }
        g_autoptr(GError) error = NULL;
        visualizer->cava = g_subprocess_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_SILENCE,
                                          &error, "cava", "-p", path, NULL);
        if (!visualizer->cava) {
            g_warning("Waybar visualizer: %s", error->message);
            return TRUE;
        }
        memset(visualizer->levels, 0, sizeof visualizer->levels);
        visualizer->input = g_data_input_stream_new(g_subprocess_get_stdout_pipe(visualizer->cava));
        g_data_input_stream_read_line_async(visualizer->input, G_PRIORITY_DEFAULT, NULL, read_audio, g_object_ref(revealer));
        visualizer->capture_view = FALSE;
        visualizer->capture_active = FALSE;
        show_capture_widgets(revealer);
        poll_workspace_status(revealer);
        visualizer->status_timer = g_timeout_add(1000, poll_workspace_status, revealer);
        gtk_stack_set_transition_type(stack, visualizer->slide);
        gtk_stack_set_visible_child(stack, revealer);
    }
    return TRUE;
}

static GtkWidget *workspace_at(GtkWidget *widget, GtkWidget *toplevel, double x, double y)
{
    if (!gtk_widget_get_mapped(widget))
        return NULL;
    GtkWidget *workspace = g_object_get_data(G_OBJECT(widget), "genesis-workspace");
    if (workspace || g_strcmp0(gtk_widget_get_name(widget), "workspaces") == 0) {
        int left, top;
        if (gtk_widget_translate_coordinates(widget, toplevel, 0, 0, &left, &top) &&
            x >= left && x < left + gtk_widget_get_allocated_width(widget) &&
            y >= top && y < top + gtk_widget_get_allocated_height(widget))
            return workspace ? workspace : widget;
    }

    if (!GTK_IS_CONTAINER(widget))
        return NULL;
    GList *children = gtk_container_get_children(GTK_CONTAINER(widget));
    GtkWidget *match = NULL;
    for (GList *child = children; child && !match; child = child->next)
        match = workspace_at(child->data, toplevel, x, y);
    g_list_free(children);
    return match;
}

static void dispatch_event(GdkEvent *event, gpointer data)
{
    guint button;

    (void)data;
    if (gdk_event_get_button(event, &button) && button == GDK_BUTTON_SECONDARY)
        return;

    gtk_main_do_event(event);
}

static gboolean overview_open;
static gboolean launcher_open;

static void sync_frame(void)
{
    GList *windows = gtk_window_list_toplevels();
    for (GList *window = windows; window; window = window->next) {
        GtkWidget *widget = window->data;
        GtkStyleContext *style = gtk_widget_get_style_context(widget);
        if (overview_open)
            gtk_style_context_add_class(style, "genesis-popup-overview");
        else
            gtk_style_context_remove_class(style, "genesis-popup-overview");
        if (launcher_open)
            gtk_style_context_add_class(style, "genesis-popup-launcher");
        else
            gtk_style_context_remove_class(style, "genesis-popup-launcher");
    }
    g_list_free(windows);
}

static void read_layer_event(GObject *source, GAsyncResult *result, gpointer unused)
{
    (void)unused;
    GDataInputStream *input = G_DATA_INPUT_STREAM(source);
    g_autofree char *line = g_data_input_stream_read_line_finish(input, result, NULL, NULL);
    if (!line) {
        overview_open = launcher_open = FALSE;
        sync_frame();
        g_object_unref(input);
        return;
    }

    const gboolean opened = g_str_has_prefix(line, "openlayer>>");
    const char *name = opened ? line + 11 : g_str_has_prefix(line, "closelayer>>") ? line + 12 : NULL;
    if (g_strcmp0(name, "43pr-asura-popups-attached") == 0) {
        overview_open = opened;
        sync_frame();
    } else if (g_strcmp0(name, "genesis-rofi-attached") == 0) {
        launcher_open = opened;
        sync_frame();
    }
    g_data_input_stream_read_line_async(input, G_PRIORITY_HIGH, NULL, read_layer_event, NULL);
}

static gboolean visualizer_event(GSocket *socket, GIOCondition condition, gpointer data)
{
    (void)condition;
    (void)data;
    char message[96];
    const gssize size = g_socket_receive(socket, message, sizeof(message) - 1, NULL, NULL);
    if (size <= 0)
        return G_SOURCE_CONTINUE;
    message[size] = '\0';

    int monitor_x, monitor_y, x, y;
    if (sscanf(message, "%d %d %d %d", &monitor_x, &monitor_y, &x, &y) != 4)
        return G_SOURCE_CONTINUE;

    GList *windows = gtk_window_list_toplevels();
    for (GList *node = windows; node; node = node->next) {
        GtkWidget *top = node->data;
        GdkWindow *window = gtk_widget_get_window(top);
        if (!window || !gtk_widget_get_mapped(top))
            continue;
        GdkMonitor *monitor = gdk_display_get_monitor_at_window(gtk_widget_get_display(top), window);
        if (!monitor)
            continue;
        GdkRectangle geometry;
        gdk_monitor_get_geometry(monitor, &geometry);
        GtkWidget *workspace = geometry.x == monitor_x && geometry.y == monitor_y
            ? workspace_at(top, top, x, y) : NULL;
        if (workspace && toggle_visualizer(workspace))
            break;
    }
    g_list_free(windows);
    return G_SOURCE_CONTINUE;
}

static void watch_visualizer(void)
{
    const char *signature = g_getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!signature)
        return;

    g_autofree char *path = g_strdup_printf("%s/genesis-waybar-%s.sock", g_get_user_runtime_dir(), signature);
    if (strlen(path) >= 104) {
        g_autofree char *digest = g_compute_checksum_for_string(G_CHECKSUM_SHA256, signature, -1);
        g_free(path);
        path = g_strdup_printf("%s/genesis-waybar-%.16s.sock", g_get_user_runtime_dir(), digest);
    }
    g_autoptr(GSocket) socket = g_socket_new(G_SOCKET_FAMILY_UNIX, G_SOCKET_TYPE_DATAGRAM, 0, NULL);
    if (!socket)
        return;
    g_autoptr(GSocketAddress) address = g_unix_socket_address_new(path);
    g_unlink(path);
    if (!g_socket_bind(socket, address, FALSE, NULL))
        return;
    g_autoptr(GSource) source = g_socket_create_source(socket, G_IO_IN, NULL);
    g_source_set_callback(source, G_SOURCE_FUNC(visualizer_event), NULL, NULL);
    g_source_attach(source, NULL);
}

static void watch_layers(void)
{
    const char *signature = g_getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!signature)
        return;
    g_autofree char *path = g_build_filename(g_get_user_runtime_dir(), "hypr", signature, ".socket2.sock", NULL);
    g_autoptr(GSocketAddress) address = g_unix_socket_address_new(path);
    g_autoptr(GSocketClient) client = g_socket_client_new();
    g_autoptr(GSocketConnection) connection = g_socket_client_connect(client, G_SOCKET_CONNECTABLE(address), NULL, NULL);
    if (!connection)
        return;
    GDataInputStream *input = g_data_input_stream_new(g_io_stream_get_input_stream(G_IO_STREAM(connection)));
    g_object_set_data_full(G_OBJECT(input), "hypr-connection", g_object_ref(connection), g_object_unref);
    g_data_input_stream_read_line_async(input, G_PRIORITY_HIGH, NULL, read_layer_event, NULL);
}

G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv)
{
    (void)argc;
    (void)argv;
    if (g_strcmp0(g_get_prgname(), "waybar") == 0) {
        gdk_event_handler_set(dispatch_event, NULL, NULL);
        watch_visualizer();
        watch_layers();
    }
}
