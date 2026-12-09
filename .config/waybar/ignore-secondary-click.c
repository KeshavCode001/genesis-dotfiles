#include <gtk/gtk.h>
#include <glib/gstdio.h>
#include <stdio.h>

enum { MAX_BAR_COUNT = 64 };

typedef struct {
    GtkWidget *canvas;
    GtkWidget *stack;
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
    stop_audio(data);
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

        revealer = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
        Visualizer *visualizer = g_new0(Visualizer, 1);
        visualizer->stack = stack;
        visualizer->canvas = gtk_drawing_area_new();
        gtk_widget_set_name(visualizer->canvas, "genesis-workspace-visualizer");
        gtk_widget_set_size_request(visualizer->canvas, 18, 18);
        gtk_box_pack_start(GTK_BOX(revealer), visualizer->canvas, TRUE, TRUE, 0);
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
        gtk_stack_set_visible_child(stack, workspace);
        stop_audio(visualizer);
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
