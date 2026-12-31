# mpv's background, messages and on-screen controls in the theme's colors.

background=color
background-color="{{ background }}"
osd-color="{{ foreground }}"
osd-outline-color="{{ background }}"
osd-selected-color="{{ accent }}"
script-opts-append="osc-background_color={{ background }}"
script-opts-append="osc-timecode_color={{ foreground }}"
script-opts-append="osc-title_color={{ foreground }}"
script-opts-append="osc-time_pos_color={{ foreground }}"
script-opts-append="osc-time_pos_outline_color={{ background }}"
script-opts-append="osc-buttons_color={{ accent }}"
script-opts-append="osc-small_buttonsL_color={{ foreground }}"
script-opts-append="osc-small_buttonsR_color={{ foreground }}"
script-opts-append="osc-top_buttons_color={{ foreground }}"
script-opts-append="osc-held_element_color={{ mix accent background 40% }}"
