<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Stremio</title>
  <desc>A diamond in the main color with a play mark in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.081) translate(-256 -254)">
    <rect x="116" y="110" width="280" height="280" rx="21" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 256 250)"/>
    <rect x="116" y="110" width="280" height="280" rx="21" fill="url(#main)" transform="rotate(45 256 250)"/>
    <path d="M212.4 191L321 250L212.4 309Z" fill="{{ icon_on_main }}" stroke="{{ icon_on_main }}" stroke-width="20" stroke-linejoin="round"/>
  </g>
</svg>
