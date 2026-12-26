<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Easy Effects</title>
  <desc>Three sliders in paper on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M172 146V354M256 146V354M340 146V354" fill="none" stroke="{{ icon_shadow }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round" opacity=".45"/>
  <circle cx="172" cy="290" r="34" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="172" cy="290" r="34" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="190" r="34" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="190" r="34" fill="{{ icon_paper }}"/>
  <circle cx="340" cy="246" r="34" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="340" cy="246" r="34" fill="{{ icon_paper }}"/>
  <circle cx="172" cy="290" r="13" fill="{{ icon_mark }}"/>
  <circle cx="256" cy="190" r="13" fill="{{ icon_mark }}"/>
  <circle cx="340" cy="246" r="13" fill="{{ icon_mark }}"/>
</svg>
