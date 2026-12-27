<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Betterbird</title>
  <desc>A phoenix with raised wings filling a disc, in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M78 150C70 300 150 420 256 420C362 420 442 300 434 150C414 214 370 262 316 280C344 206 312 130 246 122C204 118 176 142 168 178L214 172C240 174 246 196 232 222C222 242 212 262 206 282C146 264 98 214 78 150Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M78 150C70 300 150 420 256 420C362 420 442 300 434 150C414 214 370 262 316 280C344 206 312 130 246 122C204 118 176 142 168 178L214 172C240 174 246 196 232 222C222 242 212 262 206 282C146 264 98 214 78 150Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M116 252C140 284 172 304 206 312M396 252C372 284 340 304 306 312M152 322C174 342 200 354 224 358M360 322C338 342 312 354 288 358" fill="none" stroke="{{ icon_body }}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="244" cy="154" r="10" fill="{{ icon_contrast }}"/>
</svg>
