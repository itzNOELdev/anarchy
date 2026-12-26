<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Telegram</title>
  <desc>Telegram's paper plane on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M112 244C196 206 290 164 366 140C384 134 392 146 389 162L352 350C348 368 334 370 320 360L256 312L224 344C216 352 206 350 204 338L188 284L114 262C102 258 102 248 112 244Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M112 244C196 206 290 164 366 140C384 134 392 146 389 162L352 350C348 368 334 370 320 360L256 312L224 344C216 352 206 350 204 338L188 284L114 262C102 258 102 248 112 244Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M188 284L338 180C346 176 350 182 344 188L226 298L220 340Q214 348 206 342Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
</svg>
