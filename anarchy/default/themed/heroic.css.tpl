/* Heroic in the current Anarchy theme's colors. Its default theme sets the
   same variables; whatever is left out keeps Heroic's own value. */

body.Anarchy {
  --neutral-01: {{ background }};
  --neutral-02: {{ dark_background }};
  --neutral-03: {{ lighter_background }};
  --neutral-04: {{ mix background foreground 25% }};
  --neutral-05: {{ mix background foreground 50% }};
  --neutral-06: {{ mix background foreground 75% }};
  --neutral-07: {{ foreground }};
  --neutral-08: {{ foreground }};

  --on-panel: {{ foreground }};
  --on-panel-muted: {{ mix foreground background 25% }};
  --on-panel-faint: {{ mix foreground background 45% }};
  --on-nav: {{ foreground }};
  --on-nav-muted: {{ mix foreground background 25% }};
  --ink-on-accent: {{ background }};

  --background: {{ dark_background }};
  --background-darker: {{ background }};
  --background-lighter: {{ lighter_background }};
  --body-background: {{ background }};
  --current-background: {{ background }};
  --gradient-body-background: {{ background }};
  --input-background: {{ lighter_background }};
  --search-bar-background: {{ dark_background }};
  --search-bar-border: {{ lighter_background }};
  --modal-background: {{ background }};
  --modal-border: {{ lighter_background }};
  --osk-background: {{ background }};
  --osk-button-background: {{ lighter_background }};
  --osk-button-border: {{ dark_background }};
  --icons-background: {{ dark_background }};
  --divider: {{ lighter_background }};

  --brand-primary: {{ accent }};
  --brand-primary-hover: {{ mix accent foreground 20% }};
  --brand-secondary: {{ accent }};
  --brand-secondary-hover: {{ mix accent foreground 20% }};
  --gradient-brand: {{ accent }};
  --accent: {{ accent }};
  --accent-overlay: {{ mix accent foreground 20% }};
  --primary: {{ accent }};
  --primary-hover: {{ mix accent foreground 20% }};
  --secondary: {{ accent }};
  --link-highlight: {{ accent }};

  --navbar-background: {{ dark_background }};
  --navbar-active: {{ foreground }};
  --navbar-inactive: {{ mix foreground background 25% }};
  --navbar-active-background: {{ background }};
  --navbar-accent: {{ accent }};
  --sidebar-item-hover-bg: {{ lighter_background }};

  --text-default: {{ foreground }};
  --text-title: {{ foreground }};
  --text-hover: {{ foreground }};
  --text-secondary: {{ mix foreground background 25% }};
  --text-tertiary: {{ background }};
  --text-quartenary: {{ mix foreground background 45% }};

  --primary-button: {{ accent }};
  --secondary-button: {{ accent }};
  --secondary-button-overlay: {{ mix accent foreground 20% }};
  --play-button: {{ accent }};
  --install-button: {{ accent }};
  --button-stroke: {{ accent }};
  --disabled-button: {{ lighter_background }};
  --disabled-button-overlay: {{ mix background foreground 25% }};

  --action-icon: {{ mix foreground background 25% }};
  --action-icon-hover: {{ foreground }};
  --action-icon-active: {{ accent }};
  --icon-disabled: {{ mix foreground background 50% }};

  --status-success: {{ green }};
  --status-success-hover: {{ mix green foreground 20% }};
  --status-warning: {{ yellow }};
  --status-warning-hover: {{ mix yellow foreground 20% }};
  --status-danger: {{ red }};
  --status-danger-hover: {{ mix red foreground 20% }};
  --status-info: {{ blue }};
  --status-info-hover: {{ mix blue foreground 20% }};
  --success: {{ green }};
  --success-hover: {{ mix green foreground 20% }};
  --success-button: {{ green }};
  --danger: {{ red }};
  --danger-hover: {{ mix red foreground 20% }};
  --cancel-button: {{ red }};
  --cancel-button-overlay: {{ mix red foreground 20% }};
}
