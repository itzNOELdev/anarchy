<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>OrcaSlicer</title>
  <desc>An orca diving, dark with a side in the main color, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_paper }}"/>
  <path d="M146 128C196 98 292 96 336 152C352 172 356 190 380 204C392 212 382 224 366 220C356 280 312 356 214 396C194 402 182 390 196 372C212 350 220 332 218 306C206 252 200 214 236 188C196 184 160 162 146 128Z" fill-rule="evenodd" fill="{{ icon_contrast }}"/>
  <path d="M366 220C356 280 312 356 214 396C194 402 182 390 196 372C268 336 330 286 342 216Z" fill-rule="evenodd" fill="url(#main)"/>
  <ellipse cx="300" cy="158" rx="17" ry="10" fill="{{ icon_paper }}" transform="rotate(24 300 158)"/>
</svg>
