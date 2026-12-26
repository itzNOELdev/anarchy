<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>RPCS3</title>
  <desc>A rounded 3 in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M132 166H322A42 42 0 0 1 322 250H214M322 250A42 42 0 0 1 322 334H132" fill="none" stroke="{{ icon_shadow }}" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M132 166H322A42 42 0 0 1 322 250H214M322 250A42 42 0 0 1 322 334H132" fill="none" stroke="{{ icon_paper }}" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round"/>
</svg>
