<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Floorp</title>
  <desc>Floorp's F in paper in a hexagon in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M148 64H364L468 252L364 440H148L44 252Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="14" stroke-linejoin="round" transform="translate(0 10)"/>
  <path d="M148 64H364L468 252L364 440H148L44 252Z" fill-rule="evenodd" fill="url(#main)" stroke="url(#main)" stroke-width="14" stroke-linejoin="round"/>
  <path d="M160 134H372L342 190H204V224H330L300 280H204V370H146V158Q146 134 160 134Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M160 134H372L342 190H204V224H330L300 280H204V370H146V158Q146 134 160 134Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M204 224H330L300 280H204Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
