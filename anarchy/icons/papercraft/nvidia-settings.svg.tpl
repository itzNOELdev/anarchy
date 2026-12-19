<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>NVIDIA Settings</title>
  <desc>A raised graphics-control panel with NVIDIA's eye mark from Simple Icons (CC0), recolored for the active theme.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
    <path id="nvidia-mark" d="M8.948 8.798v-1.43a6.7 6.7 0 0 1 .424-.018c3.922-.124 6.493 3.374 6.493 3.374s-2.774 3.851-5.75 3.851c-.398 0-.787-.062-1.158-.185v-4.346c1.528.185 1.837.857 2.747 2.385l2.04-1.714s-1.492-1.952-4-1.952a6.016 6.016 0 0 0-.796.035m0-4.735v2.138l.424-.027c5.45-.185 9.01 4.47 9.01 4.47s-4.08 4.964-8.33 4.964c-.37 0-.733-.035-1.095-.097v1.325c.3.035.61.062.91.062 3.957 0 6.82-2.023 9.593-4.408.459.371 2.34 1.263 2.73 1.652-2.633 2.208-8.772 3.984-12.253 3.984-.335 0-.653-.018-.971-.053v1.864H24V4.063zm0 10.326v1.131c-3.657-.654-4.673-4.46-4.673-4.46s1.758-1.944 4.673-2.262v1.237H8.94c-1.528-.186-2.73 1.245-2.73 1.245s.68 2.412 2.739 3.11M2.456 10.9s2.164-3.197 6.5-3.533V6.201C4.153 6.59 0 10.653 0 10.653s2.35 6.802 8.948 7.42v-1.237c-4.84-.6-6.492-5.936-6.492-5.936z"/>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- A settings console as one thick sheet of hardware. -->
    <rect x="77" y="72" width="358" height="368" rx="27" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="77" y="72" width="358" height="368" rx="27" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="4"/>
    <path d="M104 74h304a27 27 0 0 1 27 27v45H77v-45a27 27 0 0 1 27-27Z" fill="url(#main)"/>
    <circle cx="110" cy="112" r="6" fill="{{ icon_paper }}"/>
    <circle cx="131" cy="112" r="6" fill="{{ icon_paper }}" opacity=".7"/>
    <circle cx="152" cy="112" r="6" fill="{{ icon_paper }}" opacity=".45"/>
    <rect x="98" y="162" width="316" height="245" rx="17" fill="{{ icon_paper }}"/>
    <!-- The NVIDIA eye mark, raised from the control sheet. -->
    <g transform="translate(166 161) scale(7.5)">
      <use href="#nvidia-mark" fill="{{ icon_shadow }}" transform="translate(0 .72)"/>
      <use href="#nvidia-mark" fill="url(#main)"/>
    </g>
    <!-- Three simple driver controls make this the settings panel, not a generic brand tile. -->
    <g stroke="{{ icon_edge }}" stroke-width="7" stroke-linecap="round">
      <path d="M143 342h224"/>
      <path d="M143 370h224"/>
      <path d="M143 398h224"/>
    </g>
    <g fill="{{ icon_mark }}" stroke="{{ icon_paper }}" stroke-width="5">
      <circle cx="207" cy="342" r="12"/>
      <circle cx="287" cy="370" r="12"/>
      <circle cx="338" cy="398" r="12"/>
    </g>
  </g>
</svg>
