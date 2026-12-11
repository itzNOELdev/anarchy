pelt_cli = executable('pelt',
  files('main.c') + common_sources + yyjson_sources,
  include_directories : [common_inc, yyjson_inc],
  c_args : ['-DPELT_VERSION="' + meson.project_version() + '"'],
  install : true)
