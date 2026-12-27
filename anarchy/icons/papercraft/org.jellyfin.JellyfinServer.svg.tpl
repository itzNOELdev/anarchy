<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Jellyfin Server</title>
  <desc>Jellyfin's rounded triangle in the main color on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 116C284 116 406 336 392 364S120 392 120 364S228 116 256 116ZM256 184C242 184 180 298 188 312S318 326 324 312S270 184 256 184Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M256 116C284 116 406 336 392 364S120 392 120 364S228 116 256 116ZM256 184C242 184 180 298 188 312S318 326 324 312S270 184 256 184Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="256" cy="276" r="24" fill="{{ icon_mark }}"/>
</svg>
