<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>OrcaSlicer</title>
  <desc>An orca in the main color with a slice in the highlight, on a card.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M238 112C312 92 388 134 390 214C392 276 356 314 316 344L352 398C306 400 272 392 252 370C226 396 190 406 148 396L206 336C160 300 146 236 160 186L112 122C160 126 206 124 238 112Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M238 112C312 92 388 134 390 214C392 276 356 314 316 344L352 398C306 400 272 392 252 370C226 396 190 406 148 396L206 336C160 300 146 236 160 186L112 122C160 126 206 124 238 112Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M390 214C392 276 356 314 316 344L206 336L176 306Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <ellipse cx="312" cy="168" rx="32" ry="17" fill="{{ icon_paper }}" transform="rotate(-18 312 168)"/>
</svg>
