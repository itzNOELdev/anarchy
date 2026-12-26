<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Gradia</title>
  <desc>A screenshot: a paper window with switches between four corner marks, on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M118 176V134Q118 114 138 114H180M332 114H374Q394 114 394 134V176M394 328V370Q394 390 374 390H332M180 390H138Q118 390 118 370V328" fill="none" stroke="{{ icon_shadow }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M118 176V134Q118 114 138 114H180M332 114H374Q394 114 394 134V176M394 328V370Q394 390 374 390H332M180 390H138Q118 390 118 370V328" fill="none" stroke="{{ icon_paper }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="154" y="158" width="204" height="188" rx="26" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="154" y="158" width="204" height="188" rx="26" fill="{{ icon_paper }}"/>
  <circle cx="322" cy="194" r="16" fill="{{ icon_mark }}"/>
  <rect x="180" y="186" width="92" height="16" rx="8" fill="{{ icon_ink }}"/>
  <rect x="180" y="240" width="70" height="16" rx="8" fill="{{ icon_ink }}"/>
  <rect x="276" y="230" width="60" height="34" rx="17" fill="url(#main)"/>
  <circle cx="319" cy="247" r="12" fill="{{ icon_paper }}"/>
  <rect x="180" y="294" width="88" height="16" rx="8" fill="{{ icon_ink }}"/>
  <rect x="276" y="284" width="60" height="34" rx="17" fill="{{ icon_ink }}"/>
  <circle cx="293" cy="301" r="12" fill="{{ icon_paper }}"/>
</svg>
