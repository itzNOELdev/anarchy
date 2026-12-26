<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Connections</title>
  <desc>A globe in the main color with another screen's corner over it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="226" cy="272" r="166" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="226" cy="272" r="166" fill="url(#main)"/>
  <path d="M102 190C140 160 180 172 190 204C194 244 150 250 148 284C140 306 108 300 72 330A166 166 0 0 1 102 190ZM250 306C290 296 330 316 346 344A166 166 0 0 1 246 436C226 396 224 326 250 306Z" fill-rule="evenodd" fill="{{ icon_paper }}" opacity=".5"/>
  <rect x="220" y="66" width="230" height="196" rx="26" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="220" y="66" width="230" height="196" rx="26" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M296 112L386 156L346 172L330 212Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="8" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M296 112L386 156L346 172L330 212Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="8" stroke-linejoin="round"/>
  <path d="M94 372Q150 404 206 372" fill="none" stroke="{{ icon_mark }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="94" cy="372" r="18" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="94" cy="372" r="18" fill="{{ icon_mark }}"/>
  <circle cx="206" cy="372" r="18" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="206" cy="372" r="18" fill="{{ icon_mark }}"/>
</svg>
