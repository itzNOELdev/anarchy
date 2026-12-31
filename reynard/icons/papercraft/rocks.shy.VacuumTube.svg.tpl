<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>VacuumTube</title>
  <desc>A television in paper with a play mark in the main color, on a tile in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="url(#main)"/>
  <path d="M256 112C330 112 356 124 366 160C380 214 380 270 392 356Q392 372 378 372H134Q120 372 120 356C132 270 132 214 146 160C156 124 182 112 256 112Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M256 112C330 112 356 124 366 160C380 214 380 270 392 356Q392 372 378 372H134Q120 372 120 356C132 270 132 214 146 160C156 124 182 112 256 112Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <rect x="176" y="160" width="160" height="140" rx="36" fill="{{ icon_on_paper }}"/>
  <path d="M228.9 193L297 230L228.9 267Z" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="14" stroke-linejoin="round"/>
  <rect x="176" y="328" width="160" height="16" rx="8" fill="{{ icon_ink }}" opacity=".6"/>
</svg>
