<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Disk Usage Analyzer</title>
  <desc>A disk cut into slices of the main color, the highlight and paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M250 262L436 262A186 186 0 0 1 107.5 381.6Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M250 262L436 262A186 186 0 0 1 107.5 381.6Z" fill="url(#main)"/>
  <path d="M250 262L107.5 381.6A186 186 0 0 1 250 76Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M250 262L107.5 381.6A186 186 0 0 1 250 76Z" fill="{{ icon_paper }}"/>
  <path d="M268 244L268 58A186 186 0 0 1 454 244Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M268 244L268 58A186 186 0 0 1 454 244Z" fill="{{ icon_mark }}"/>
</svg>
