plug_files = files(
    'Backend/Device.vala',
    'Backend/DeviceManager.vala',
    'Backend/WacomTool.vala',
    'Backend/WacomToolMap.vala',
    'Views/StylusView.vala',
    'Views/TabletView.vala',
    'Widgets/DrawingArea.vala',
    'MainPage.vala',
    'Plug.vala'
)

switchboard_dep = dependency('orbylissettings')
switchboard_plugsdir = switchboard_dep.get_pkgconfig_variable('plugsdir', define_variable: ['libdir', libdir])

gtk_deps = [
    dependency('gtk4')
]

if meson.get_compiler('vala').version().version_compare('>=0.56.1')
    gtk_deps += [
        dependency('gtk4-wayland')
    ]
endif

plug_deps = [
    gtk_deps,
    dependency('glib-2.0'),
    dependency('gio-2.0'),
    dependency('gobject-2.0'),
    dependency('granite-9'),
    dependency('gtk4'),
    dependency('libadwaita-1'),
    dependency('libwacom'),
    dependency('gudev-1.0'),
    switchboard_dep
]

shared_module(
    meson.project_name(),
    plug_files,
    config_file,
    dependencies: plug_deps,
    install: true,
    install_dir : join_paths(switchboard_plugsdir, 'hardware')
)

