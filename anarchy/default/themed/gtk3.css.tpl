/* Anarchy's colours for GTK 3 apps, on top of adw-gtk3. The same as gtk4.css. */

@define-color window_bg_color {{ dark_background }};
@define-color window_fg_color {{ foreground }};
@define-color view_bg_color {{ background }};
@define-color view_fg_color {{ foreground }};
@define-color headerbar_bg_color {{ dark_background }};
@define-color headerbar_fg_color {{ foreground }};
@define-color headerbar_backdrop_color {{ dark_background }};
@define-color sidebar_bg_color {{ dark_background }};
@define-color sidebar_fg_color {{ foreground }};
@define-color sidebar_backdrop_color {{ dark_background }};
@define-color secondary_sidebar_bg_color {{ dark_background }};
@define-color secondary_sidebar_fg_color {{ foreground }};
@define-color secondary_sidebar_backdrop_color {{ dark_background }};
@define-color card_bg_color {{ background }};
@define-color card_fg_color {{ foreground }};
@define-color dialog_bg_color {{ dark_background }};
@define-color dialog_fg_color {{ foreground }};
@define-color popover_bg_color {{ background }};
@define-color popover_fg_color {{ foreground }};
@define-color overview_bg_color {{ dark_background }};
@define-color overview_fg_color {{ foreground }};
@define-color thumbnail_bg_color {{ background }};
@define-color thumbnail_fg_color {{ foreground }};
@define-color accent_bg_color {{ accent }};
@define-color accent_fg_color {{ background }};
@define-color accent_color {{ accent }};
@define-color destructive_bg_color {{ red }};
@define-color destructive_fg_color {{ background }};
@define-color destructive_color {{ red }};
@define-color success_bg_color {{ green }};
@define-color success_fg_color {{ background }};
@define-color success_color {{ green }};
@define-color warning_bg_color {{ yellow }};
@define-color warning_fg_color {{ background }};
@define-color warning_color {{ yellow }};
@define-color error_bg_color {{ red }};
@define-color error_fg_color {{ background }};
@define-color error_color {{ red }};

/* adw-gtk3 has white here whatever the accent. */
button.suggested-action:not(.flat) {
  color: @accent_fg_color;
  background-color: @accent_bg_color;
}
button.destructive-action:not(.flat) {
  color: @destructive_fg_color;
  background-color: @destructive_bg_color;
}
