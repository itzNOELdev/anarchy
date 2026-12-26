<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Pika Backup</title>
  <desc>A stack of discs, the top one a clock turning back, in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <ellipse cx="256" cy="386" rx="160" ry="62" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <ellipse cx="256" cy="386" rx="160" ry="62" fill="{{ icon_orange }}"/>
  <ellipse cx="256" cy="346" rx="170" ry="72" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <ellipse cx="256" cy="346" rx="170" ry="72" fill="{{ icon_mark }}"/>
  <circle cx="256" cy="218" r="164" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="218" r="164" fill="url(#main)"/>
  <path d="M185.5 158.9A92 92 0 1 1 185.5 277.1" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M185.5 158.9A92 92 0 1 1 185.5 277.1" fill="none" stroke="{{ icon_paper }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M150 118L196 128L170 184Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="8" stroke-linejoin="round"/>
  <path d="M256 164V224L300 250" fill="none" stroke="{{ icon_shadow }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M256 164V224L300 250" fill="none" stroke="{{ icon_paper }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
