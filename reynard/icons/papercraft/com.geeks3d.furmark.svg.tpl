<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>FurMark</title>
  <desc>A fire in the main color with a hotter flame in the highlight and orange.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 446C140 446 68 384 68 292C68 238 98 204 96 150C134 172 148 200 146 236C182 200 218 130 196 50C278 80 304 148 294 212C320 194 328 162 322 122C370 158 380 198 372 238C392 228 402 206 402 180C434 216 446 254 444 292C440 384 372 446 256 446Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 446C140 446 68 384 68 292C68 238 98 204 96 150C134 172 148 200 146 236C182 200 218 130 196 50C278 80 304 148 294 212C320 194 328 162 322 122C370 158 380 198 372 238C392 228 402 206 402 180C434 216 446 254 444 292C440 384 372 446 256 446Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M256 446C178 446 130 406 132 344C134 306 160 284 166 248C190 264 200 284 200 306C232 284 252 244 246 198C294 232 304 274 298 312C318 306 328 290 330 268C366 296 380 320 380 348C378 408 330 446 256 446Z" fill-rule="evenodd" fill="{{ icon_mark_on_main }}"/>
  <path d="M256 446C210 446 184 420 186 386C190 350 222 344 240 296C268 324 274 342 272 364C284 360 292 350 296 338C318 356 326 372 326 390C324 424 298 446 256 446Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
</svg>
