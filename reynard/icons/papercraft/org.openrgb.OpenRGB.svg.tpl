<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>OpenRGB</title>
  <desc>A ring of colors with a light bulb's socket below it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M212 330H300V408Q300 442 256 442Q212 442 212 408Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M212 330H300V408Q300 442 256 442Q212 442 212 408Z" fill-rule="evenodd" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 206L256 56A150 150 0 0 1 406 206Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 206L256 56A150 150 0 0 1 406 206Z" fill="url(#main)"/>
  <path d="M256 206L406 206A150 150 0 0 1 256 356Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 206L406 206A150 150 0 0 1 256 356Z" fill="{{ icon_mark }}"/>
  <path d="M256 206L256 356A150 150 0 0 1 106 206Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 206L256 356A150 150 0 0 1 106 206Z" fill="{{ icon_orange }}"/>
  <path d="M256 206L106 206A150 150 0 0 1 256 56Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 206L106 206A150 150 0 0 1 256 56Z" fill="{{ icon_red }}"/>
  <circle cx="256" cy="206" r="56" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M232 232H280L292 358H220Z" fill-rule="evenodd" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M214 376H298M214 402H298" fill="none" stroke="{{ icon_ink }}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
