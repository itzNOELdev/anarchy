<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Kate</title>
  <desc>A swift diving across a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M96 210C136 176 188 164 232 184C258 142 316 108 404 98C384 164 344 210 294 236C336 232 376 246 412 282C370 304 322 306 284 292C304 334 304 380 280 428C262 380 238 340 212 308C190 278 186 246 198 222C166 206 130 204 96 210Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
