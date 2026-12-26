/* Yami, OBS's own theme, in the current Anarchy theme's colors.
   anarchy-theme-set-obs adds OBS's dark icons for a light theme. */

@OBSThemeMeta {
    name: 'Anarchy';
    id: 'org.anarchy.Anarchy';
    extends: 'com.obsproject.Yami';
    author: 'Anarchy';
    dark: 'true';
}

@OBSThemeVars {
    --grey1: {{ mix background foreground 32% }};
    --grey2: {{ mix background foreground 24% }};
    --grey3: {{ mix background foreground 19% }};
    --grey4: {{ mix background foreground 14% }};
    --grey5: {{ mix background foreground 9% }};
    --grey6: {{ background }};
    --grey7: {{ dark_background }};
    --grey8: {{ darker_background }};

    --blue1: {{ mix blue foreground 15% }};
    --blue2: {{ blue }};
    --blue3: {{ mix blue background 35% }};
    --blue4: {{ mix blue background 50% }};
    --blue5: {{ mix blue background 65% }};
    --blue6: {{ mix blue background 75% }};

    --red1: {{ red }};
    --red2: {{ mix red background 15% }};
    --red3: {{ mix red background 35% }};
    --red4: {{ mix red background 50% }};
    --red5: {{ mix red background 65% }};
    --red6: {{ mix red background 75% }};

    --green1: {{ green }};
    --green2: {{ mix green background 15% }};
    --green3: {{ mix green background 35% }};
    --green4: {{ mix green background 50% }};
    --green5: {{ mix green background 65% }};
    --green6: {{ mix green background 75% }};

    --yellow1: {{ yellow }};
    --yellow2: {{ mix yellow background 15% }};
    --yellow3: {{ mix yellow background 35% }};
    --yellow4: {{ mix yellow background 50% }};
    --yellow5: {{ mix yellow background 65% }};
    --yellow6: {{ mix yellow background 75% }};

    --purple1: {{ magenta }};
    --purple2: {{ mix magenta background 15% }};
    --purple3: {{ mix magenta background 35% }};
    --purple4: {{ mix magenta background 50% }};
    --purple5: {{ mix magenta background 65% }};
    --purple6: {{ mix magenta background 75% }};

    --teal1: {{ cyan }};
    --teal2: {{ mix cyan background 15% }};
    --teal3: {{ mix cyan background 35% }};
    --teal4: {{ mix cyan background 50% }};
    --teal5: {{ mix cyan background 65% }};
    --teal6: {{ mix cyan background 75% }};

    --bg_window: var(--grey7);
    --bg_base: var(--grey6);
    --bg_preview: var(--grey8);

    /* Text sits on these, so they stay near the background. */
    --primary: {{ mix background accent 40% }};
    --primary_light: {{ mix background accent 28% }};
    --primary_lighter: {{ accent }};
    --primary_dark: {{ mix background accent 30% }};
    --primary_darker: {{ mix background accent 20% }};

    --text: {{ foreground }};
    --text_light: {{ foreground }};
    --text_muted: {{ mix foreground background 34% }};
    --text_disabled: {{ mix foreground background 50% }};
    --text_inactive: {{ foreground }};

    --separator_hover: {{ foreground }};
}
