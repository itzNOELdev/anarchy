<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Jellyfin</title>
  <desc>Jellyfin's rounded triangle in the main color around a smaller one in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.063) translate(-256 -254)">
    <path d="M256 58C292 58 456 356 438 392S74 428 74 392S220 58 256 58ZM256 146C238 146 152 306 162 324S340 342 350 324S274 146 256 146Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <path d="M256 58C292 58 456 356 438 392S74 428 74 392S220 58 256 58ZM256 146C238 146 152 306 162 324S340 342 350 324S274 146 256 146Z" fill-rule="evenodd" fill="url(#main)"/>
    <path d="M256 212C266 212 312 296 306 306S210 312 206 306S246 212 256 212Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M256 212C266 212 312 296 306 306S210 312 206 306S246 212 256 212Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  </g>
</svg>
