<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>PortProton</title>
  <desc>An atom in paper with a nucleus in the highlight, on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M256 116A54 134 0 0 1 256 384A54 134 0 0 1 256 116ZM256 134A36 116 0 0 0 256 366A36 116 0 0 0 256 134Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M256 116A54 134 0 0 1 256 384A54 134 0 0 1 256 116ZM256 134A36 116 0 0 0 256 366A36 116 0 0 0 256 134Z" fill-rule="evenodd" fill="{{ icon_paper }}" transform="rotate(60 256 250)"/>
  <path d="M256 116A54 134 0 0 1 256 384A54 134 0 0 1 256 116ZM256 134A36 116 0 0 0 256 366A36 116 0 0 0 256 134Z" fill-rule="evenodd" fill="{{ icon_paper }}" transform="rotate(-60 256 250)"/>
  <circle cx="256" cy="250" r="32" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="250" r="32" fill="{{ icon_mark }}"/>
  <circle cx="372" cy="183" r="14" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="372" cy="183" r="14" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="384" r="14" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="256" cy="384" r="14" fill="{{ icon_paper }}"/>
  <circle cx="140" cy="183" r="14" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="140" cy="183" r="14" fill="{{ icon_paper }}"/>
</svg>
