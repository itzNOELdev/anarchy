<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Flameshot</title>
  <desc>A flame in paper and the highlight on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M320 92C346 196 420 214 386 306C366 362 302 388 232 384C160 380 116 336 118 276C160 306 188 300 196 272C178 214 214 176 252 154C250 196 262 214 280 220C300 178 296 130 320 92Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M320 92C346 196 420 214 386 306C366 362 302 388 232 384C160 380 116 336 118 276C160 306 188 300 196 272C178 214 214 176 252 154C250 196 262 214 280 220C300 178 296 130 320 92Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M328 218C338 264 354 292 330 324C304 356 250 358 220 336C262 330 276 304 278 276C298 270 316 248 328 218Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M166 304C196 312 224 296 232 262C246 296 232 330 204 336C184 336 168 322 166 304Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
</svg>
