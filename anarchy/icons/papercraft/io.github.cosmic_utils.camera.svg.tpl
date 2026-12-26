<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Camera</title>
  <desc>A paper camera with a round lens, on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M182 150L200 120H312L330 150H378Q404 150 404 176V344Q404 370 378 370H134Q108 370 108 344V176Q108 150 134 150Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M182 150L200 120H312L330 150H378Q404 150 404 176V344Q404 370 378 370H134Q108 370 108 344V176Q108 150 134 150Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="262" r="82" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="256" cy="262" r="58" fill="url(#main)"/>
  <circle cx="236" cy="240" r="16" fill="{{ icon_paper }}"/>
  <circle cx="366" cy="188" r="14" fill="{{ icon_mark }}"/>
</svg>
