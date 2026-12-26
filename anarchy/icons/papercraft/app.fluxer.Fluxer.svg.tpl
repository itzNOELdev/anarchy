<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Fluxer</title>
  <desc>Two waves in paper and the highlight on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M156 216C196 160 226 172 256 200S316 240 356 184" fill="none" stroke="{{ icon_shadow }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M156 216C196 160 226 172 256 200S316 240 356 184" fill="none" stroke="{{ icon_paper }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M156 316C196 260 226 272 256 300S316 340 356 284" fill="none" stroke="{{ icon_shadow }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M156 316C196 260 226 272 256 300S316 340 356 284" fill="none" stroke="{{ icon_mark }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
