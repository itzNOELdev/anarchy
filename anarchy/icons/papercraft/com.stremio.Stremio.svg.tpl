<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Stremio</title>
  <desc>A diamond in the main color with a play mark in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="116" y="110" width="280" height="280" rx="44" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 256 250)"/>
  <rect x="116" y="110" width="280" height="280" rx="44" fill="url(#main)" transform="rotate(45 256 250)"/>
  <path d="M212.4 191L321 250L212.4 309Z" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M212.4 191L321 250L212.4 309Z" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="20" stroke-linejoin="round"/>
</svg>
