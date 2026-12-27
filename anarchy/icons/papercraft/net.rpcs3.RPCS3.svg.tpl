<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>RPCS3</title>
  <desc>A rounded 3 of three bars, the middle one in the highlight, on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M136 164H318A43 43 0 0 1 318 250" fill="none" stroke="{{ icon_shadow }}" stroke-width="46" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M136 164H318A43 43 0 0 1 318 250" fill="none" stroke="url(#main)" stroke-width="46" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M318 250A43 43 0 0 1 318 336H136" fill="none" stroke="{{ icon_shadow }}" stroke-width="46" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M318 250A43 43 0 0 1 318 336H136" fill="none" stroke="url(#main)" stroke-width="46" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M212 250H322" fill="none" stroke="{{ icon_mark }}" stroke-width="46" stroke-linecap="butt" stroke-linejoin="round"/>
</svg>
