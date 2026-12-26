/* Anarchy's colours for Firefox. A theme picked in Firefox keeps its own: those
   set lwtheme. */

:root:not([lwtheme]) {
  --toolbox-background-color: {{ background }} !important;
  --toolbox-background-color-inactive: {{ background }} !important;
  --toolbox-background-image: none !important;
  --toolbox-text-color: {{ foreground }} !important;
  --toolbox-text-color-inactive: {{ foreground }} !important;
  --toolbar-background-color: color-mix(in srgb, {{ foreground }} 8%, {{ background }}) !important;
  --toolbar-text-color: {{ foreground }} !important;
  --toolbarbutton-icon-fill: {{ foreground }} !important;
  --toolbar-field-background-color: {{ background }} !important;
  --toolbar-field-background-color-focus: {{ background }} !important;
  --toolbar-field-text-color: {{ foreground }} !important;
  --toolbar-field-text-color-focus: {{ foreground }} !important;
  --tab-background-color-selected: color-mix(in srgb, {{ foreground }} 14%, {{ background }}) !important;
  --tab-text-color-selected: {{ foreground }} !important;
  --panel-background-color: {{ background }} !important;
  --panel-text-color: {{ foreground }} !important;
  --chrome-content-separator-color: color-mix(in srgb, {{ foreground }} 12%, {{ background }}) !important;
  --focus-outline-color: {{ accent }} !important;
}
