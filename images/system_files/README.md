# System files

`shared/` is copied onto the root of every Anarchy image (`cp -a shared/. /`), after the packages and the desktop are installed. Files the desktop itself ships are installed from `anarchy/` by `build_files/install-desktop.sh`; this tree holds only what belongs to the image, such as the login manager's config.
