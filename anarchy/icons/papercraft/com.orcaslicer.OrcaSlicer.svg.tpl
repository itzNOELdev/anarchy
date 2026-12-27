<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>OrcaSlicer</title>
  <desc>An orca with a slice in the main color, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_paper }}"/>
  <path d="M238 112C312 92 388 134 390 214C392 276 356 314 316 344L352 398C306 400 272 392 252 370C226 396 190 406 148 396L206 342C152 306 134 248 152 184L118 132C160 122 200 124 238 112Z" fill-rule="evenodd" fill="{{ icon_contrast }}"/>
  <path d="M388 232C384 286 352 318 316 344L300 354L186 324Q176 316 170 306Z" fill-rule="evenodd" fill="url(#main)"/>
  <ellipse cx="312" cy="168" rx="32" ry="17" fill="{{ icon_paper }}" transform="rotate(-18 312 168)"/>
</svg>
