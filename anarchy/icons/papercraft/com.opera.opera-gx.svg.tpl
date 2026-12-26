<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Opera GX</title>
  <desc>Opera GX's O drawn as outlines, with the inner edge in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="256" cy="250" r="172" fill="none" stroke="url(#main)" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M256 112C312 112 336 178 336 250S312 388 256 388S176 322 176 250S200 112 256 112Z" fill="none" stroke="{{ icon_mark }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M284 112C350 128 380 188 380 250S350 372 284 388" fill="none" stroke="url(#main)" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
