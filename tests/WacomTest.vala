/* usage: wacom-test tools|page
 *
 * There is no tablet to plug in: devices are announced on the device manager's own signal, and the styli are looked
 * up in libwacom's database as installed. */

string cache;

void spin (uint milliseconds) {
    var deadline = get_monotonic_time () + milliseconds * TimeSpan.MILLISECOND;
    while (get_monotonic_time () < deadline) {
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

Gee.ArrayList<Gtk.Widget> find_all (Gtk.Widget root, Type type) {
    var found = new Gee.ArrayList<Gtk.Widget> ();
    if (root.get_type ().is_a (type)) {
        found.add (root);
    }

    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        found.add_all (find_all (child, type));
    }

    return found;
}

bool has_label (Gtk.Widget root, string text) {
    foreach (var widget in find_all (root, typeof (Gtk.Label))) {
        if (((Gtk.Label) widget).label == text) {
            return true;
        }
    }

    return false;
}

/* A stylus in libwacom's database with this many buttons that senses pressure, or 0 */
uint64 stylus_with (int buttons) {
    var database = new Wacom.DeviceDatabase ();
    for (int id = 1; id < 0x3000; id++) {
        unowned var stylus = database.get_stylus_for_id (id);
        if (stylus != null && stylus.get_num_buttons () == buttons &&
            Wacom.AxisTypeFlags.PRESSURE in stylus.get_axes ()) {
            return id;
        }
    }

    return 0;
}

Wacom.Backend.Device tablet (string vendor, string product, Wacom.Backend.Device.DeviceType type) {
    return new Wacom.Backend.Device () {
        device_file = "/dev/input/event-none", vendor_id = vendor, product_id = product, dev_type = type
    };
}

Gee.ArrayList<Wacom.Backend.WacomTool> tools_of (Wacom.Backend.WacomToolMap map, Wacom.Backend.Device device) {
    try {
        return map.list_tools (device);
    } catch (WacomException e) {
        error (e.message);
    }
}

/* Which pen has been used on which tablet is remembered between runs */
/* The default settings path is written in terms of the constructor's `serial` parameter, and valac copies it into the
 * caller as it stands: a caller needs a variable of that name, as the page's own callers have */
Wacom.Backend.WacomTool make_tool (uint64 serial, uint64 id) {
    return new Wacom.Backend.WacomTool (serial, id);
}

void test_remembered_tools () {
    var map = new Wacom.Backend.WacomToolMap ();
    var device = tablet ("056a", "0001", TABLET);
    assert_cmpint (tools_of (map, device).size, CompareOperator.EQ, 0);
    assert_null (map.lookup_tool (0x1234, "056a:0001"));

    var pen = make_tool (0x1234, 0x802);
    assert_cmpstr (pen.settings_path, CompareOperator.EQ, "/org/gnome/desktop/peripherals/stylus/1234/");
    map.add_relation ("056a:0001", pen);
    map.add_relation ("056a:0001", pen);
    map.add_relation ("056a:0002", pen);
    assert_true (map.lookup_tool (0x1234, "056a:0001") == pen);
    assert_cmpint (tools_of (map, device).size, CompareOperator.EQ, 1);

    var reread = new Wacom.Backend.WacomToolMap ();
    var stored = reread.lookup_tool (0x1234, "056a:0001");
    assert_nonnull (stored);
    assert_true (stored.id == 0x802 && stored.serial == 0x1234);
    assert_cmpint (tools_of (reread, device).size, CompareOperator.EQ, 1);
    assert_cmpint (tools_of (reread, tablet ("056a", "0002", TABLET)).size, CompareOperator.EQ, 1);
    assert_cmpint (tools_of (reread, tablet ("056a", "0003", TABLET)).size, CompareOperator.EQ, 0);
}

/* A pen without a serial number is known only by the tablet it was used on */
void test_pen_without_serial () {
    var map = new Wacom.Backend.WacomToolMap ();
    var pen = make_tool (0, 0x802);
    map.add_relation ("056a:00ff", pen);
    assert_true (map.lookup_tool (0, "056a:00ff") == pen);
    assert_null (map.lookup_tool (0, "056a:0000"));

    // Read back, its kind has to come from the tablet; with no tablet there, that is an error and not a guess
    var reread = new Wacom.Backend.WacomToolMap ();
    try {
        reread.list_tools (tablet ("056a", "00ff", TABLET));
        assert_not_reached ();
    } catch (WacomException e) {
        assert_true (e is WacomException.LIBWACOM_ERROR);
    }
}

/* A damaged cache is passed over, entry by entry */
void test_damaged_cache () {
    var dir = Path.build_filename (cache, "org.orbylis.settings", "wacom");
    try {
        FileUtils.set_contents (Path.build_filename (dir, "tools"),
            "[zz]\nID=802\n[aa]\nID=zz\n[bb]\nOther=1\n[cc]\nID=802\n");
        FileUtils.set_contents (Path.build_filename (dir, "devices"),
            "[056a:0010]\nStyli=cc;missing;\n[056a:0011]\nOther=1\n");
    } catch (FileError e) {
        error (e.message);
    }

    // Each bad entry is warned about
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
    var map = new Wacom.Backend.WacomToolMap ();
    assert_nonnull (map.lookup_tool (0xcc, ""));
    assert_null (map.lookup_tool (0xaa, ""));
    assert_null (map.lookup_tool (0xbb, ""));
    assert_cmpint (tools_of (map, tablet ("056a", "0010", TABLET)).size, CompareOperator.EQ, 1);
    assert_cmpint (tools_of (map, tablet ("056a", "0011", TABLET)).size, CompareOperator.EQ, 0);
}

Gtk.ComboBoxText combo_beside (Gtk.Widget root, string label) {
    foreach (var widget in find_all (root, typeof (Gtk.Label))) {
        if (((Gtk.Label) widget).label == label) {
            return (Gtk.ComboBoxText) widget.get_next_sibling ();
        }
    }

    error ("no setting called %s", label);
}

Gtk.Scale scale_beside (Gtk.Widget root, string label) {
    foreach (var widget in find_all (root, typeof (Gtk.Label))) {
        if (((Gtk.Label) widget).label == label) {
            return (Gtk.Scale) widget.get_next_sibling ();
        }
    }

    error ("no setting called %s", label);
}

/* The page or view of the case that is running, in a window */
void show (Gtk.Widget widget) {
    var window = new Gtk.Window () { child = widget, default_width = 800, default_height = 600 };
    window.present ();
}

void remove_tree (string path) {
    if (FileUtils.test (path, FileTest.IS_DIR) && !FileUtils.test (path, FileTest.IS_SYMLINK)) {
        try {
            var dir = Dir.open (path);
            unowned string? name;
            while ((name = dir.read_name ()) != null) {
                remove_tree (Path.build_filename (path, name));
            }
        } catch (FileError e) {
            error (e.message);
        }
    }

    assert_cmpint (FileUtils.remove (path), CompareOperator.EQ, 0);
}

/* The folder the tool map keeps its files in: empty at the start of each case. GLib remembers the cache folder, so
 * that one stays for the run */
void set_up (void* fixture) {
    DirUtils.create_with_parents (Path.build_filename (cache, "org.orbylis.settings", "wacom"), 0700);
}

void tear_down (void* fixture) {
    remove_tree (Path.build_filename (cache, "org.orbylis.settings"));
}

void tear_down_page (void* fixture) {
    var toplevels = Gtk.Window.get_toplevels ();
    var windows = new GenericArray<Gtk.Window> ();
    for (uint i = 0; i < toplevels.get_n_items (); i++) {
        windows.add ((Gtk.Window) toplevels.get_item (i));
    }

    for (uint i = 0; i < windows.length; i++) {
        windows[i].destroy ();
    }

    spin (50);
    tear_down (fixture);
}

void test_stylus_view () {
    var view = new Wacom.StylusView ();
    show (view);
    assert_false (view.is_stylus_supported (make_tool (1, 0x7ffffff)));

    var two = stylus_with (2);
    assert_true (two != 0);
    var pen = make_tool (0x42, two);
    assert_true (view.is_stylus_supported (pen));
    var settings = new Settings.with_path ("org.gnome.desktop.peripherals.tablet.stylus", pen.settings_path);
    settings.set_value ("pressure-curve", new Variant.parsed ("[25, 0, 100, 75]"));
    view.set_device (pen);
    spin (100);

    // The stored curve sets the slider, and the slider stores a curve
    var tip = scale_beside (view, "Tip Pressure Feel");
    assert_cmpfloat (tip.get_value (), CompareOperator.EQ, 4);
    tip.set_value (6);
    assert_cmpstr (settings.get_value ("pressure-curve").print (false), CompareOperator.EQ, "[75, 0, 100, 25]");
    tip.set_value (0);
    assert_cmpstr (settings.get_value ("pressure-curve").print (false), CompareOperator.EQ, "[0, 75, 25, 100]");

    combo_beside (view, "Top Button Action").active_id = "back";
    combo_beside (view, "Bottom Button Action").active_id = "middle";
    assert_cmpstr (settings.get_string ("secondary-button-action"), CompareOperator.EQ, "back");
    assert_cmpstr (settings.get_string ("button-action"), CompareOperator.EQ, "middle");

    // The test area opens on request
    Gtk.Button? test = null;
    foreach (var widget in find_all (view, typeof (Gtk.Button))) {
        if (((Gtk.Button) widget).label == "Test Settings") {
            test = (Gtk.Button) widget;
        }
    }

    test.clicked ();
    spin (200);
    Granite.Dialog? dialog = null;
    foreach (var top in Gtk.Window.list_toplevels ()) {
        if (top is Granite.Dialog && top.visible) {
            dialog = (Granite.Dialog) top;
        }
    }

    assert_nonnull (dialog);
    assert_cmpint (find_all (dialog, typeof (Wacom.Widgets.DrawingArea)).size, CompareOperator.EQ, 1);
    dialog.response (Gtk.ResponseType.CLOSE);
    assert_false (dialog.visible);

    // Other pens offer the buttons they have
    var one = stylus_with (1);
    if (one != 0) {
        view.set_device (make_tool (0x43, one));
        combo_beside (view, "Button Action").active_id = "right";
    }

    var three = stylus_with (3);
    if (three != 0) {
        var third = make_tool (0x44, three);
        view.set_device (third);
        combo_beside (view, "Middle Button Action").active_id = "forward";
        combo_beside (view, "Bottom Button Action").active_id = "back";
        var other = new Settings.with_path ("org.gnome.desktop.peripherals.tablet.stylus", third.settings_path);
        assert_cmpstr (other.get_string ("button-action"), CompareOperator.EQ, "forward");
        assert_cmpstr (other.get_string ("tertiary-button-action"), CompareOperator.EQ, "back");
    }

}

void test_tablet_view () {
    var view = new Wacom.TabletView ();
    view.device_key = "056a:0357";
    var settings = new Settings.with_path ("org.gnome.desktop.peripherals.tablet",
                                           "/org/gnome/desktop/peripherals/tablets/056a:0357/");
    var mapping = (Gtk.ComboBoxText) find_all (view, typeof (Gtk.ComboBoxText))[0];
    var left = (Gtk.Switch) find_all (view, typeof (Gtk.Switch))[0];
    mapping.active_id = "relative";
    left.active = true;
    assert_cmpstr (settings.get_string ("mapping"), CompareOperator.EQ, "relative");
    assert_true (settings.get_boolean ("left-handed"));
}

void test_plug () {
    var plug = new Wacom.Plug ();
    var widget = plug.get_widget ();
    assert_true (widget == plug.get_widget ());
    show (widget);
    spin (200);

    var manager = Wacom.Backend.DeviceManager.get_default ();
    if (manager.list_devices (TABLET).size == 0) {
        var stack = (Gtk.Stack) find_all (widget, typeof (Gtk.Stack))[0];
        assert_true (stack.visible_child is Granite.Placeholder);
    }

    // A pen already used on a tablet is shown when the tablet appears
    var pen = make_tool (0x99, stylus_with (2));
    Wacom.Backend.WacomToolMap.get_default ().add_relation ("056a:0357", pen);
    var name = new Wacom.DeviceDatabase ();
    unowned var stylus = name.get_stylus_for_id ((int) pen.id);
    // A tablet's screen or buttons are not the tablet
    manager.device_added (tablet ("056a", "0357", TABLET | PAD));
    manager.device_added (tablet ("056a", "0357", MOUSE));
    assert_false (has_label (widget, stylus.get_name ()));
    manager.device_added (tablet ("056a", "0357", TABLET));
    assert_true (has_label (widget, stylus.get_name ()));
    manager.device_removed (tablet ("056a", "0357", TABLET));

    Gee.TreeMap<string, string>? results = null;
    plug.search.begin ("pen", (obj, res) => results = plug.search.end (res));
    spin (100);
    assert_cmpint (results.size, CompareOperator.EQ, 0);
}

int main (string[] args) {
    var area = args.length > 1 ? args[1] : "tools";
    try {
        cache = DirUtils.make_tmp ("wacom-test-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }

    Environment.set_variable ("XDG_CACHE_HOME", cache, true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    if (area == "tools") {
        // The first map finds no cache yet, which it warns about
        Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
        var suite = new TestSuite ("tools");
        suite.add (new TestCase ("remembered", set_up, (fixture) => test_remembered_tools (), tear_down));
        suite.add (new TestCase ("without-serial", set_up, (fixture) => test_pen_without_serial (), tear_down));
        suite.add (new TestCase ("damaged-cache", set_up, (fixture) => test_damaged_cache (), tear_down));
        TestSuite.get_root ().add_suite ((owned) suite);
    } else {
        Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR);
        if (!Gtk.init_check ()) {
            remove_tree (cache);
            return 77;
        }

        Adw.init ();
        // The stylus view hangs its test dialog off the application's window
        var app = new Gtk.Application ("org.orbylis.settings.wacom.Test", ApplicationFlags.NON_UNIQUE);
        try {
            app.register ();
        } catch (Error e) {
            error (e.message);
        }

        GLib.Application.set_default (app);
        var suite = new TestSuite ("page");
        suite.add (new TestCase ("stylus", set_up, (fixture) => test_stylus_view (), tear_down_page));
        suite.add (new TestCase ("tablet", set_up, (fixture) => test_tablet_view (), tear_down_page));
        suite.add (new TestCase ("plug", set_up, (fixture) => test_plug (), tear_down_page));
        TestSuite.get_root ().add_suite ((owned) suite);
    }

    var status = Test.run ();
    remove_tree (cache);
    return status;
}
