<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Kate</title>
  <desc>A bird of three blades in paper, diving across a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M112 170C196 120 292 128 392 100C356 168 300 202 236 214C300 212 344 196 386 176C346 260 268 280 222 268C254 296 298 310 344 306C296 354 220 352 186 288C168 256 186 226 214 204C176 184 148 178 112 170Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M112 170C196 120 292 128 392 100C356 168 300 202 236 214C300 212 344 196 386 176C346 260 268 280 222 268C254 296 298 310 344 306C296 354 220 352 186 288C168 256 186 226 214 204C176 184 148 178 112 170Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M186 288C206 326 206 362 176 396C166 356 162 318 186 288Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M186 288C206 326 206 362 176 396C166 356 162 318 186 288Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
