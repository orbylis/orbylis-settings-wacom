
Name:           orbylis-settings-wacom
Version:        27.0
Release:        %autorelease -b 7
Summary:        Drawing tablet settings page
License:        GPL-3.0-or-later
URL:            https://github.com/orbylis/orbylis-settings-wacom
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  sassc
BuildRequires:  git
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(granite-9)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(gtk4-wayland)
BuildRequires:  pkgconfig(gudev-1.0)
BuildRequires:  pkgconfig(libadwaita-1)
BuildRequires:  pkgconfig(libwacom)
BuildRequires:  pkgconfig(orbylissettings)
Requires:       libwacom

BuildRequires:  dbus-daemon
BuildRequires:  xorg-x11-server-Xvfb

%description
settings-wacom originated at elementary OS
(https://github.com/elementary/settings-wacom). It has been heavily modified
and is now maintained by Orbylis Desktop.

%prep
%autosetup

%build
%meson 
%meson_build

%install
%meson_install
%find_lang org.orbylis.settings.wacom

%check
# as the repositories' CI runs them: a virtual X display, no accessibility bus, software rendering
export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=x11
export XDG_RUNTIME_DIR="$(mktemp -d)"
xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs --timeout-multiplier 3

%files -f org.orbylis.settings.wacom.lang
%license COPYING
%{_libdir}/orbylissettings/
%{_metainfodir}/org.orbylis.settings.wacom.metainfo.xml

%changelog
%autochangelog
