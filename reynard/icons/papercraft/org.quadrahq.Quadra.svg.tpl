<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Quadra</title>
  <desc>Squares turned inside one another on a tilted tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="82" y="76" width="348" height="348" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(-12 256 250)"/>
  <rect x="82" y="76" width="348" height="348" rx="28" fill="url(#main)" transform="rotate(-12 256 250)"/>
  <path d="M131 138L351 115L386 356L154 387Z" fill="none" stroke="{{ icon_on_main }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M209 130L378 242L290 378L141 262Z" fill="none" stroke="{{ icon_on_main }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="218" y="212" width="76" height="76" rx="8" fill="{{ icon_on_main }}" transform="rotate(-12 256 250)"/>
</svg>
