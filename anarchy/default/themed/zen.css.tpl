/* Anarchy's colours for Zen Browser. Zen puts its own on each element, so these
   have to be important. A space given a colour in Zen keeps it: only the ones
   without carry zen-default-theme. */

:root[zen-default-theme="true"] {
  --zen-primary-color: {{ accent }} !important;
  --zen-branding-bg: {{ background }} !important;
  --zen-branding-bg-reverse: {{ foreground }} !important;
  --toolbox-textcolor: {{ foreground }} !important;
  --toolbar-text-color: {{ foreground }} !important;
  --arrowpanel-background: {{ background }} !important;
  --arrowpanel-color: {{ foreground }} !important;
  --zen-themed-toolbar-bg-transparent: {{ background }} !important;
}

:root[zen-default-theme="true"] :is(#zen-browser-background, #zen-toolbar-background) {
  --zen-main-browser-background: {{ background }} !important;
  --zen-main-browser-background-toolbar: {{ background }} !important;
}
